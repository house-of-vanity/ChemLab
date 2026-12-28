#!/usr/bin/env python3
'''Build-time PubChem identity audit; never called by the simulator.
Default mode looks up new records only. Review the resulting exact structure,
formula, charge and stereochemistry before running classify_substances.py.
'''
import argparse
import json
import time
import urllib.parse
import urllib.request
import urllib.error
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
DATA=ROOT/"crates/sim/data"
BASE="https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound/"
ALIASES={"THF":"tetrahydrofuran","Sodium":"sodium ion","Hydrochloric acid":"hydrogen chloride","Oxygen":"dioxygen","Nitrogen":"dinitrogen","Iodine":"diiodine","Acetone enol":"prop-1-en-2-ol","Glycine anion":"glycinate","Glycine cation":"glycinium","Glycine zwitterion":"glycine zwitterion","Lactic acid (unassigned)":"lactic acid","Silicone oil":"polydimethylsiloxane"}

def lookup(namespace, query):
    url=BASE+namespace+"/"+urllib.parse.quote(query,safe="")+"/property/MolecularFormula,Charge,SMILES,InChIKey/JSON"
    for attempt in range(3):
        try:
            with urllib.request.urlopen(url,timeout=15) as result:
                data=json.load(result)["PropertyTable"]["Properties"]
            return data[:10]
        except urllib.error.HTTPError as error:
            if error.code==404:return []
            if error.code not in (429,500,502,503,504):raise
        except (OSError,ValueError,KeyError):
            if attempt==2:raise
        time.sleep(1.+attempt)
    raise RuntimeError(f"Unable to verify {namespace}: {query}")

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--refresh",action="store_true")
    parser.add_argument("--id",help="Re-check one specific identity")
    args=parser.parse_args()
    file=DATA/"structure_identity_evidence.json"
    old=json.loads(file.read_text(encoding="utf-8")) if file.exists() else {}
    catalog=json.loads((ROOT/"game/molecules/catalog.json").read_text(encoding="utf-8"))["molecules"]
    records=json.loads((DATA/"substance_properties.json").read_text(encoding="utf-8"))["substances"]
    if args.id and not any(s["id"]==args.id for s in records):raise ValueError("Unknown ID")
    for record in records:
        ident=record["id"];name=record["name"]
        if args.id and ident!=args.id:continue
        if not (args.refresh or args.id) and ident in old:continue
        smiles=catalog.get(name,{}).get("smiles") or record.get("classification",{}).get("smiles")
        query_name=ALIASES.get(name,name)
        structure_matches=lookup("smiles",smiles) if smiles else []
        time.sleep(.28)
        name_matches=lookup("name",query_name);time.sleep(.28)
        if not structure_matches and not name_matches and ident!="silicone-oil":
            raise ValueError(f"{name}: identity unresolved, review alternate primary source")
        old[ident]={"name":name,"existing_formula":record["formula"],"project_smiles":smiles,"structure_matches":structure_matches,"name_matches":name_matches}
        file.write_text(json.dumps(old,indent=2)+"\n",encoding="utf-8")
        print(ident,"checked",flush=True)
if __name__=="__main__":main()
