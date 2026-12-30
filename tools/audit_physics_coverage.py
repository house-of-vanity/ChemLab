#!/usr/bin/env python3
"""Deterministic evidence/coverage inventory. Does not manufacture missing constants."""
import argparse
from collections import Counter
import itertools
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "crates/sim/data"
registry = json.loads((DATA / "substance_properties.json").read_text(encoding="utf-8"))
phase = json.loads((DATA / "phase_equilibria.json").read_text(encoding="utf-8"))
# Evidence origin and solver implementation are independent. Reject partial or
# unsourced interaction provenance rather than letting a new record blend in.
provenances = {"measured", "derived", "reference", "illustrative_estimate"}
for i in registry["interactions"]:
    if (i.get("provenance") not in provenances or
        any(not isinstance(i.get(k), str) or not i[k].strip() for k in ("derivation_method", "derivation_domain", "derivation_uncertainty")) or
        not isinstance(i.get("references"), list) or not i["references"] or
        any(not isinstance(ref, str) or not ref.strip() for ref in i["references"]) or
        (i["provenance"] == "illustrative_estimate" and i["status"] == "validated")):
        raise SystemExit(f"Interaction evidence provenance incomplete or invalid: {i.get('id')}")
interaction_by_id = {i["id"]: i for i in registry["interactions"]}
by_name = {s["name"]: s for s in registry["substances"]}
pure = {s["id"]: s for s in phase["pure"]}
liquid_ids = {s["id"] for s in registry["substances"] if s["phase"] == "liquid"}
if len(pure) != len(phase["pure"]) or set(pure) != liquid_ids:
    raise SystemExit("Every ordinary liquid requires one explicit saturation model or not-modeled record")
for model in pure.values():
    method = model["method"]
    if not model.get("source") or not model.get("note") or model["t_min_k"] >= model["t_max_k"]:
        raise SystemExit(f"Invalid phase evidence/domain: {model['id']}")
    if method not in {"iapws", "antoine", "antoine_anchor", "clausius_clapeyron", "log_temperature", "heat_capacity_clapeyron", "tabulated", "unavailable"}:
        raise SystemExit(f"Unknown saturation method: {model['id']}")
    if method == "unavailable" and model.get("status") != "not_modeled":
        raise SystemExit(f"Unavailable saturation requires explicit limitation: {model['id']}")
    if method == "tabulated":
        points = model.get("segments", [])
        if (len(points) < 2 or any(len(row)!=2 or row[0]<=0 or row[1]<=0 for row in points)
            or any(a[0]>=b[0] for a,b in zip(points,points[1:]))
            or not model.get("uncertainty") or model["t_min_k"]<points[0][0] or model["t_max_k"]>points[-1][0]):
            raise SystemExit(f"Invalid bounded measured saturation table: {model['id']}")
    if method != "unavailable":
        properties = by_name[model["name"]]["properties"]
        for key in ("boiling_point_k", "enthalpy_vaporization_j_mol"):
            # Explicitly unsupported atmospheric boiling (e.g. decomposing
            # high boilers) is a documented property gap, not an invented number.
            prop = properties.get(key)
            if prop is None or not prop.get("source"):
                raise SystemExit(f"Active ordinary-liquid model missing phase reference: {model['id']} / {key}")

models = {tuple(sorted(by_name[n]["id"] for n in p["components"])): p for p in phase["pairs"]}
requirements = {
    "liquid": ["density_kg_m3", "heat_capacity_j_kg_k", "dynamic_viscosity_pa_s", "thermal_conductivity_w_m_k", "surface_tension_n_m", "refractive_index", "boiling_point_k", "enthalpy_vaporization_j_mol"],
    "solid": ["density_kg_m3", "heat_capacity_j_kg_k", "melting_point_k"],
    "gas": ["heat_capacity_j_kg_k", "dynamic_viscosity_pa_s", "thermal_conductivity_w_m_k"],
    "unknown": [],
}
items = []
for s in sorted(registry["substances"], key=lambda s:s["id"]):
    fields = {k: (s["properties"][k]["evidence"] if k in s["properties"] else "missing") for k in requirements[s["phase"]]}
    if s["phase"] == "liquid":
        model = pure.get(s["id"], {})
        fields["saturation_curve"] = model.get("status", "missing")
        bp = s["properties"].get("boiling_point_k", {}).get("value")
        fields["boiling_domain"] = ("not_modeled" if model["method"] == "unavailable" else
            "normal_point_in_declared_domain" if bp is not None and bp <= model["t_max_k"] else
            "subboiling_or_reduced_pressure_only")
    links = [i["id"] for i in registry["interactions"] if s["id"] in i["participants"]]
    if s["phase"] in ("solid", "gas"):
        water_links = [i for i in registry["interactions"] if sorted(i["participants"]) == sorted([s["id"], "water"]) and i["kind"] in ("solubility", "equilibrium")]
        fields["water_partition_evidence"] = "registered" if water_links else "missing"
    items.append({"interaction_ids":links,"id": s["id"], "phase": s["phase"], "identity": "identified" if s.get("formula") and s.get("molar_mass_g_mol") else "unspecified", "structure_classification":s.get("classification",{}).get("status","missing"), "mayr_reference_status": "literature-only" if s.get("mayr") else "not-audited", "fields":fields, "coverage": "catalog_only" if s["phase"] == "unknown" else "requires_review" if any(v in ("missing", "not_modeled") for v in fields.values()) else "reference_values_present"})
liquids = sorted(s["id"] for s in registry["substances"] if s["phase"] == "liquid")
pairs = []
for pair in itertools.combinations(liquids,2):
    evidence = [i["id"] for i in registry["interactions"] if sorted(i["participants"])==list(pair)]
    model = models.get(pair)
    # A solubility or density measurement does not establish VLE.
    vle_evidence = [i for i in evidence if interaction_by_id[i]["kind"]=="equilibrium" and "-vle-" in i]
    pairs.append({"participants":pair,"vle":model["method"] if model else "evidence_only" if vle_evidence else "missing", "interactions":evidence, "vle_interactions":vle_evidence})
identity_pairs = []
by_id = {s["id"]: s for s in registry["substances"]}
for pair in itertools.combinations(sorted(by_id), 2):
    evidence = [i["id"] for i in registry["interactions"] if sorted(i["participants"]) == list(pair)]
    cooccurrence = [i["id"] for i in registry["interactions"] if len(i["participants"]) > 2 and all(x in i["participants"] for x in pair)]
    direct = [interaction_by_id[i] for i in evidence]
    direct_status = ("modeled" if any(i["status"] in ("validated", "approximate") for i in direct)
        else "nonreactivity_reference" if any(i["kind"]=="inert_gas" and i["status"]!="unknown" for i in direct)
        else "evidence_only" if any(i["status"]!="unknown" for i in direct) else "unknown")
    identity_pairs.append({"participants":pair,"status":"registered" if evidence else "multi_participant_context_only" if cooccurrence else "catalog_context" if any(by_id[x]["phase"]=="unknown" for x in pair) else "uncharacterized", "interactions":evidence,"multi_participant_context":cooccurrence,"direct_evidence_status":direct_status})
summary={"identity_pairs":len(identity_pairs),"substances":len(items),"liquids":len(liquids),"pure_curves":sum(s["method"]!="unavailable" for s in pure.values()),"liquid_pairs":len(pairs),"active_pairs":sum(p["vle"] in ("nrtl","ideal") for p in pairs),"evidence_only_pairs":sum(p["vle"]=="evidence_only" for p in pairs),"missing_pairs":sum(p["vle"]=="missing" for p in pairs),"catalog_only":sum(s["coverage"]=="catalog_only" for s in items)}
summary["pure_normal_boiling_reference"] = sum("boiling_point_k" in by_id[i]["properties"] for i in liquids)
summary["pure_latent_reference"] = sum("enthalpy_vaporization_j_mol" in by_id[i]["properties"] for i in liquids)
summary["pure_normal_boiling_domain"] = sum(i["fields"].get("boiling_domain")=="normal_point_in_declared_domain" for i in items)
summary["direct_pair_evidence"] = dict(sorted(Counter(p["direct_evidence_status"] for p in identity_pairs).items()))
summary["interaction_status"] = dict(sorted(Counter(i["status"] for i in registry["interactions"]).items()))
summary["interaction_provenance"] = dict(sorted(Counter(i["provenance"] for i in registry["interactions"]).items()))
out=json.dumps({"schema_version":1,"summary":summary,"substances":items,"liquid_binary_pairs":pairs,"identity_pairs":identity_pairs},indent=2)+"\n"
parser=argparse.ArgumentParser();parser.add_argument("--check",action="store_true");args=parser.parse_args();path=DATA/"physics_coverage.json"
if args.check:
    if not path.exists() or path.read_text(encoding="utf-8")!=out:raise SystemExit("Physics coverage stale; regenerate audit and review model gates")
else:path.write_text(out,encoding="utf-8")
print(summary)
