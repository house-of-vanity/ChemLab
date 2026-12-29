#!/usr/bin/env python3
'''Offline structure classification from a previously verified PubChem snapshot.

RDKit is build-time only. Site roles are structural possibilities, never
reaction execution, pKa, solvent compatibility, rates, or safety advice.
The PubChem snapshot records the exact structural/name queries and results.
'''
import argparse
import json
import re
from collections import defaultdict
from pathlib import Path
from rdkit import Chem, rdBase

ROOT=Path(__file__).resolve().parents[1]
DATA=ROOT/"crates/sim/data"
REG=DATA/"substance_properties.json"
EVIDENCE=DATA/"structure_identity_evidence.json"
IUPAC="https://goldbook.iupac.org/terms/view/F02555"
LEWIS="https://goldbook.iupac.org/terms/view/L03511"
NUCLEOPHILE="https://goldbook.iupac.org/terms/view/N04249"
ELECTROPHILE="https://goldbook.iupac.org/terms/view/E02020"
# Distinguish whole functional groups rather than re-counting their subgroups.
# Query atom 0 is the central anchor (for C=C/unsaturation use both atoms).
PATTERNS={
 "primary-alcohol":"[CX4;H2,H3][OX2H]",
 "secondary-alcohol":"[CX4H1][OX2H]",
 "tertiary-alcohol":"[CX4H0][OX2H]",
 "phenol":"[OX2H]c",
 "phenolate":"[O-]c",
 "enol":"[OX2H][CX3]=[CX3]",
 "enolate":"[O-][CX3]=[CX3]",
 "aldehyde":"[CX3H1](=O)[#6]",
 "ketone":"[CX3](=O)([#6])[#6]",
 "carboxylic-acid":"[CX3](=O)[OX2H]",
 "carboxylate":"[CX3](=O)[O-]",
 "ester":"[CX3](=O)[OX2H0][#6]",
 "amide":"[CX3](=O)[NX3]",
 "anhydride":"[OX2]([CX3]=O)[CX3]=O",
 "acyl-halide":"[CX3](=O)[F,Cl,Br,I]",
 "ether":"[OX2;!$(O-[CX3]=O);!$(O-S=O);!$(O-P=O)]([#6])[#6]",
 "primary-amine":"[NX3H2+0;!$(N-C=O);!$(N-S=O)][#6]",
 "secondary-amine":"[NX3H1+0;!$(N-C=O);!$(N-S=O)]([#6])[#6]",
 "tertiary-amine":"[NX3H0+0;!$(N-C=O);!$(N-S=O)]([#6])([#6])[#6]",
 "ammonium-site":"[NX4+]",
 "pyridine-like-n":"[nH0+0]",
 "pyrrole-like-n":"[nH]",
 "aromatic-n-cation":"[n+]",
 "nitrile":"[CX2]#[NX1]",
 "nitro":"[N+](=O)[O-]",
 "alkene":"[CX3]=[CX3]",
 "alkyne":"[CX2]#[CX2]",
 "alkyl-halide":"[CX4][F,Cl,Br,I]",
 "aryl-halide":"[c][F,Cl,Br,I]",
 "thiol":"[SX2H][#6]",
 "sulfide":"[SX2]([#6])[#6]",
 "sulfoxide":"[SX3](=O)([#6])[#6]",
 "sulfone":"[SX4](=O)(=O)([#6])[#6]",
 "sulfonic-acid":"[SX4](=O)(=O)([OX2H])[#6]",
 "sulfonate-ester":"[SX4](=O)(=O)([OX2H0][#6])[#6]",
 "sulfonate-ion":"[SX4](=O)(=O)([O-])[#6]",
 "phosphate-ester":"[PX4](=O)(O)(O)[OX2][#6]",
 "phosphine":"[PX3+0;!$(P=O)][#6]",
}
QUERIES={k:Chem.MolFromSmarts(v) for k,v in PATTERNS.items()}
assert all(q is not None for q in QUERIES.values())
SOLVENTS={"water","acetone","ethanol","ethyl-acetate","glycerol","benzene","toluene","thf","diethyl-ether","propylene-glycol","triacetin"}
INORGANIC={"water":"water","ammonia":"ammonia","ammonium":"ammonium","hydroxide":"hydroxide-ion",
 "chloride":"halide-ion","hydrochloric-acid":"hydrogen-halide","sodium":"metal-cation",
 "sodium-hydroxide":"ionic-salt","sodium-chloride":"ionic-salt","potassium-sulfate":"ionic-salt",
 "calcium-carbonate":"ionic-salt","carbonate":"carbonate-ion","bicarbonate":"bicarbonate-ion",
 "sulfate":"sulfate-ion","bisulfate":"hydrogen-sulfate-ion","sulfuric-acid":"inorganic-oxoacid",
 "carbon-dioxide":"inorganic-oxide","iron":"elemental-metal","magnesium":"elemental-metal",
 "oxygen":"diatomic-element","nitrogen":"diatomic-element","iodine":"diatomic-element",
 "potassium-metal":"elemental-metal","sodium-metal":"elemental-metal","potassium-hydroxide":"ionic-salt","hydrogen":"diatomic-element",
 "argon":"noble-gas","helium":"noble-gas","neon":"noble-gas","aluminium-chloride":"metal-halide"}
def atom_formula(f):
    return sorted(re.findall(r"([A-Z][a-z]?)([0-9]*)",f or ""))
def canonical(smiles):
    m=Chem.MolFromSmiles(smiles)
    if m is None: raise ValueError(f"invalid structure {smiles}")
    return Chem.MolToSmiles(m,isomericSmiles=True)

def classify(smiles,identity):
    m=Chem.MolFromSmiles(smiles)
    hits={}
    for group,q in QUERIES.items():
        matches=m.GetSubstructMatches(q,uniquify=True)
        if matches:
            unique={tuple(sorted(x)) if group in {"alkene","alkyne","anhydride","alkyl-halide","aryl-halide"} else (x[0],) for x in matches}
            hits[group]=sorted(unique)
    rings=[tuple(sorted(r)) for r in m.GetRingInfo().AtomRings() if all(m.GetAtomWithIdx(i).GetIsAromatic() for i in r)]
    if rings:hits["aromatic-ring"]=sorted(set(rings))
    if identity in INORGANIC:hits[INORGANIC[identity]]=[tuple(range(m.GetNumAtoms()))]
    elif all(a.GetSymbol() in ("C","H") for a in m.GetAtoms()) and not hits:hits["saturated-hydrocarbon"]=[tuple(range(m.GetNumAtoms()))]
    # Group counts reflect unique centers. Full SMARTS matches are used for
    # context; the public anchors are indexed into the stored canonical SMILES.
    sites=defaultdict(lambda:{"roles":set(),"availability":"not-applicable","lone_pairs":None})
    carbonyl=set()
    for atom in m.GetAtoms():
        i=atom.GetIdx();e=atom.GetSymbol();ch=atom.GetFormalCharge()
        if e=="C" and any(b.GetBondType()==Chem.BondType.DOUBLE and b.GetOtherAtom(atom).GetSymbol()=="O" for b in atom.GetBonds()):carbonyl.add(i)
    for atom in m.GetAtoms():
        i=atom.GetIdx();e=atom.GetSymbol();ch=atom.GetFormalCharge();neighbors=list(atom.GetNeighbors());h=atom.GetTotalNumHs()
        if e in {"O","N","S","P","F","Cl","Br","I"} or (e=="C" and ch<0):
            st=sites[i]
            n=Chem.GetPeriodicTable().GetNOuterElecs(atom.GetAtomicNum())-ch-atom.GetTotalValence()-atom.GetNumRadicalElectrons()
            st["lone_pairs"]=n//2 if n>=0 and n%2==0 else None
            if identity in {"oxygen","nitrogen","iodine"}:
                st["availability"]="elemental-electronic-state";st["roles"].add("electronic-state-specific")
                if identity=="oxygen":st["lone_pairs"]=None # O2 triplet not encoded by simple Lewis SMILES
            elif not st["lone_pairs"]:
                st["availability"]="no-available-pair"
            elif e in {"F","Cl","Br","I"} and ch==0:
                st["availability"]="covalently-bound"
            else:
                amide=e=="N" and not atom.GetIsAromatic() and any(nbr.GetIdx() in carbonyl or (nbr.GetSymbol() in ("S","P") and any(b.GetBondType()==Chem.BondType.DOUBLE and b.GetOtherAtom(nbr).GetSymbol()=="O" for b in nbr.GetBonds())) for nbr in neighbors)
                pyrrole=False
                # Pyridine-like aromatic N is identified by its explicit SMARTS match.
                if e=="N" and atom.GetIsAromatic():pyrrole=not any(i==x[0] for x in m.GetSubstructMatches(QUERIES["pyridine-like-n"])) and ch==0
                resonant=e=="O" and (ch<0 and any(nbr.GetIsAromatic() or nbr.GetIdx() in carbonyl or nbr.GetSymbol() in {"S","P"} or any(b.GetBondType()==Chem.BondType.DOUBLE for b in nbr.GetBonds()) for nbr in neighbors) or any(nbr.GetIsAromatic() or (nbr.GetIdx() in carbonyl and not any(b.GetOtherAtom(atom).GetIdx()==nbr.GetIdx() and b.GetBondType()==Chem.BondType.DOUBLE for b in atom.GetBonds())) for nbr in neighbors))
                if amide or pyrrole:st["availability"]="delocalized-suppressed"
                else:
                    st["availability"]="resonance-modulated" if resonant else "context-dependent"
                    st["roles"].update(["electron-pair-donor","proton-acceptor-candidate","nucleophile-candidate"])
            if h>0 and (e in {"O","N","S","P"} or identity=="hydrochloric-acid"):st["roles"].add("proton-donor-candidate")
        if i in carbonyl and identity not in {"carbonate","bicarbonate","calcium-carbonate"}:
            sites[i]["roles"].add("electrophile-candidate")
        if e=="C" and h>0 and any(n.GetIdx() in carbonyl for n in neighbors) and not atom.GetIsAromatic():
            sites[i]["roles"].add("alpha-h-site")
        if e=="C" and not atom.GetIsAromatic() and any(n.GetSymbol() in {"F","Cl","Br","I"} for n in neighbors):
            sites[i]["roles"].add("polarized-carbon-site")
        if e=="C" and (atom.GetIsAromatic() or any(b.GetBondType()==Chem.BondType.DOUBLE and b.GetOtherAtom(atom).GetSymbol()=="C" for b in atom.GetBonds())):
            sites[i]["roles"].add("pi-donor-candidate")
        if e in {"Al","Na","K","Ca","Mg","Fe"} and (ch>0 or identity=="aluminium-chloride"):
            sites[i]["roles"].add("lewis-acid-candidate")
        if e=="C" and identity in {"acetone-enolate","ethyl-acetoacetate-enolate"} and any(b.GetBondType()==Chem.BondType.DOUBLE and b.GetOtherAtom(atom).GetSymbol()=="C" and any(n.GetSymbol()=="O" and n.GetFormalCharge()<0 for n in b.GetOtherAtom(atom).GetNeighbors()) for b in atom.GetBonds()):
            sites[i]["roles"].add("delocalized-carbon-nucleophile-candidate")
    rows=[]
    for i,st in sorted(sites.items()):
        atom=m.GetAtomWithIdx(i)
        rows.append({"atom_index":i,"element":atom.GetSymbol(),"formal_charge":atom.GetFormalCharge(),"lone_pairs":st["lone_pairs"],"availability":st["availability"],"roles":sorted(st["roles"])})
    groups=[{"id":g,"count":len(v),"anchors":[list(a) for a in v]} for g,v in sorted(hits.items())]
    return groups,rows,m.GetNumAtoms(),Chem.GetFormalCharge(m)

def build():
    reg=json.loads(REG.read_text(encoding="utf-8"));evidence=json.loads(EVIDENCE.read_text(encoding="utf-8"))
    assert set(evidence)=={s["id"] for s in reg["substances"]},"new substance requires an internet identity audit"
    statuses=defaultdict(int)
    for s in reg["substances"]:
        ident=s["id"];entry=evidence[ident];prior=entry["project_smiles"];candidates=entry["structure_matches"]+entry["name_matches"]
        if ident=="silicone-oil":
            c={"status":"material-family","source":"https://pubchem.ncbi.nlm.nih.gov/compound/Polydimethylsiloxanes; https://technical.gelest.com/brochures/silicone-fluids/conventional-silicone-fluids/","smiles":None,"formal_charge":None,"atom_count":0,"family":"siloxane-polymer","groups":[],"sites":[],"material_roles":["solvent"],"note":"No single molecular structure or chain length; no group count, charge distribution or quantitative properties inferred."}
        else:
            assert candidates, f"unverified identity {ident}"
            candidate=candidates[0];assert atom_formula(candidate["MolecularFormula"])==atom_formula(s["formula"]),f"formula mismatch {ident}"
            ref=canonical(candidate["SMILES"]);smiles=canonical(prior) if prior else ref
            # Exact structures include assigned/unassigned stereochemistry and
            # distinguish tautomers and charged forms.
            status="verified-structure" if prior and ref==smiles else "verified-name" if not prior else "representation-reviewed"
            groups,sites,count,charge=classify(smiles,ident)
            assert charge==candidate["Charge"],f"charge mismatch {ident}"
            c={"status":status,"source":f"https://pubchem.ncbi.nlm.nih.gov/compound/{candidate['CID']}","smiles":smiles,"formal_charge":charge,"atom_count":count,"family":"inorganic" if ident in INORGANIC else "organic","groups":groups,"sites":sites,"material_roles":["solvent"] if ident in SOLVENTS else [],"note":"Structural candidates only; protonation and reaction require separate evidence and conditions."}
            if status=="representation-reviewed":c["note"]+=" PubChem standardized representation differs; preserve the audited project structure and never infer reaction parameters."
            if ident in {"benzalacetone","dibenzalacetone","lactic-acid-unassigned"}:c["note"]+=" Unassigned stereochemistry stays unassigned."
            if ident in {"oxygen","nitrogen","iodine","iron","magnesium","aluminium-chloride","calcium-carbonate","potassium-sulfate","sodium-chloride","sodium-hydroxide"}:c["note"]+=" Formula-unit/Lewis representation is not the bulk electronic or crystal state."
        # These roles describe the deliberately bounded virtual ledger, not
        # reactive-metal handling or a prediction of physical chemistry.
        if ident in {"potassium-metal", "sodium-metal"}:
            c["material_roles"]=["formal-reactant", "surface-visual"]
            c["note"]="Elemental metal; registry-defined symbolic water interaction only. No physical dosing or rate prediction."
        elif ident in {"potassium-hydroxide", "hydrogen"}:
            c["material_roles"]=["formal-product-only"]
            c["note"]="Verified identity. Only the formal stoichiometric product is represented; no validated transport, gas pressure, solvation or kinetics model."
        c["rules_source"]=IUPAC+"; "+LEWIS+"; "+NUCLEOPHILE+"; "+ELECTROPHILE+"; https://www.rdkit.org/docs/source/rdkit.Chem.FunctionalGroups.html"
        s["classification"]=c;statuses[c["status"]]+=1
    # Structural regressions: no duplicate ether inside ester; no amine
    # proton acceptor after protonation; pyridine vs aromatic pyrrole.
    by_id={s["id"]:s["classification"] for s in reg["substances"]}
    def count(k,g):return next((x["count"] for x in by_id[k]["groups"] if x["id"]==g),0)
    assert count("edta","carboxylic-acid")==4 and count("edta","tertiary-amine")==2
    assert count("glycerol","primary-alcohol")==2 and count("glycerol","secondary-alcohol")==1
    assert count("ethyl-acetate","ether")==0 and count("ethyl-acetate","ester")==1
    assert count("acetone","ketone")==1 and sum("alpha-h-site" in x["roles"] for x in by_id["acetone"]["sites"])==2
    assert by_id["water"]["sites"][0]["lone_pairs"]==2
    assert not any("electron-pair-donor" in x["roles"] for x in by_id["ammonium"]["sites"])
    for smi,expected in [("n1ccccc1",True),("c1cc[nH]c1",False),("[nH+]1ccccc1",False),("NC=O",False)]:
        _,ss,_,_=classify(canonical(smi),"test")
        assert any(x["element"]=="N" and "proton-acceptor-candidate" in x["roles"] for x in ss)==expected,smi
    print("Classified",len(by_id),"records with RDKit",rdBase.rdkitVersion,dict(statuses))
    return json.dumps(reg,indent=2,ensure_ascii=False)+"\n"

if __name__=="__main__":
    ap=argparse.ArgumentParser();ap.add_argument("--check",action="store_true");args=ap.parse_args()
    output=build()
    if args.check:
        assert json.loads(REG.read_text(encoding="utf-8"))==json.loads(output),"classification stale"
    else:REG.write_text(output,encoding="utf-8")
