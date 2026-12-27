"""Build reproducible structural graphics and metadata. Runtime has no RDKit dependency."""
import json
from pathlib import Path
from rdkit import Chem, rdBase
from rdkit.Chem import Crippen, Draw, rdDepictor, Descriptors, rdMolDescriptors
from rdkit.Chem.Draw.rdMolDraw2D import MolDraw2DCairo
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"game"/"molecules"
ENTRIES={
 "Phenol":"Oc1ccccc1", "Phenolate":"[O-]c1ccccc1",
 "EDTA":"O=C(O)CN(CC(=O)O)CCN(CC(=O)O)CC(=O)O",
 "Acetone":"CC(=O)C", "Acetone enol":"C=C(C)O", "Acetone enolate":"C=C(C)[O-]",
 "Ethyl acetoacetate":"CC(=O)CC(=O)OCC",
 "Ethyl acetoacetate enol":"CC(O)=CC(=O)OCC",
 "Ethyl acetoacetate enolate":"CC([O-])=CC(=O)OCC",
 "Benzaldehyde":"O=Cc1ccccc1", "Glycine":"NCC(=O)O",
 "Glycine cation":"[NH3+]CC(=O)O", "Glycine zwitterion":"[NH3+]CC(=O)[O-]", "Glycine anion":"NCC(=O)[O-]",
 "Water":"O","Acetic acid":"CC(=O)O","Ethanol":"CCO","Ethyl acetate":"CC(=O)OCC",
 "Ammonia":"N", "Ammonium":"[NH4+]", "Carbon dioxide":"O=C=O",
 "Hydrochloric acid":"Cl","Chloride":"[Cl-]", "Sodium hydroxide":"[Na+].[OH-]",
 "Sulfate":"[O-]S(=O)(=O)[O-]", "Sodium chloride":"[Na+].[Cl-]", "Sodium":"[Na+]", "Hydroxide":"[OH-]",
 "Oxygen":"O=O","Nitrogen":"N#N","Iron":"[Fe]","Magnesium":"[Mg]","Iodine":"II",
 "Glycerol":"OCC(O)CO","Benzene":"c1ccccc1","Toluene":"Cc1ccccc1",
 "Methyl chloride":"CCl","Aluminium chloride":"[Al](Cl)(Cl)Cl",
 "Bromobenzene":"Brc1ccccc1","Bromoethane":"CCBr","Allyl bromide":"C=CCBr",
 "Acetaldehyde":"CC=O","THF":"C1CCOC1","Diethyl ether":"CCOCC",
 # Do not assign unresolved stereo to formal reaction ledger products.
 "Benzalacetone":"CC(=O)C=Cc1ccccc1","Dibenzalacetone":"O=C(C=Cc1ccccc1)C=Cc1ccccc1",
 "Lactic acid (stereo A)":"C[C@H](O)C(=O)O","Lactic acid (stereo B)":"C[C@@H](O)C(=O)O","Lactic acid (unassigned)":"CC(O)C(=O)O",
 "Citric acid":"O=C(O)CC(O)(CC(=O)O)C(=O)O",
 "Bicarbonate":"O=C(O)[O-]","Carbonate":"O=C([O-])[O-]",
 "Argon":"[Ar]","Sulfuric acid":"OS(=O)(=O)O","Bisulfate":"OS(=O)(=O)[O-]",
 "Ethane":"CC","Propene":"C=CC","2-Phenylpropan-2-ol":"CC(O)(C)c1ccccc1",
 "1-Phenylethanol":"CC(O)c1ccccc1","Diphenylmethanol":"OC(c1ccccc1)c1ccccc1",
 "2-Methylbutan-2-ol":"CCC(C)(C)O","Butan-2-ol":"CCC(C)O","1-Phenylpropan-1-ol":"CCC(O)c1ccccc1",
 "2-Methylpent-4-en-2-ol":"C=CCC(C)(C)O","Pent-4-en-2-ol":"C=CCC(C)O","1-Phenylbut-3-en-1-ol":"C=CCC(O)c1ccccc1",
}
PATTERNS={
 "phenol":"[OX2H]c","phenolate":"[O-]c","amine":"[NX3;!$(N-C=O)]",
 "carboxylic acid":"[CX3](=O)[OX2H]","carboxylate":"[CX3](=O)[O-]",
 "ketone":"[#6][CX3](=O)[#6]","aldehyde":"[CX3H1](=O)[#6]",
 "ester":"[CX3](=O)[OX2][#6]","alcohol":"[CX4][OX2H]",
 "aromatic ring":"a1aaaaa1","carbonyl alpha-H":"[CX3](=O)[CX4;!H0]",
 "ether":"[#6][OX2][#6]","alkene":"[CX3]=[CX3]",
}
OUT.mkdir(parents=True,exist_ok=True)
data={}
for name,smiles in ENTRIES.items():
    m=Chem.MolFromSmiles(smiles)
    if m is None: raise ValueError(f"{name}: invalid SMILES")
    canonical=Chem.MolToSmiles(m,isomericSmiles=True)
    file=name.lower().replace(" ","_")+".png"
    # Explicit H labels for small species; 2D coordinates preserve assigned chirality.
    dm=Chem.Mol(m)
    if dm.GetNumAtoms() <= 2: dm=Chem.AddHs(dm)
    rdDepictor.Compute2DCoords(dm)
    drawer=MolDraw2DCairo(360,180)
    opts=drawer.drawOptions()
    opts.clearBackground=True
    opts.setBackgroundColour((0.95,0.97,0.99))
    opts.padding=0.12
    opts.addStereoAnnotation=True
    drawer.DrawMolecule(dm)
    drawer.FinishDrawing()
    (OUT/file).write_bytes(drawer.GetDrawingText())
    charge=Chem.GetFormalCharge(m)
    groups=[g for g,p in PATTERNS.items() if m.HasSubstructMatch(Chem.MolFromSmarts(p))]
    data[name]={"smiles":canonical,"image":file,"groups":groups,"charge":charge,"formula":rdMolDescriptors.CalcMolFormula(m),"molar_mass_g_mol":round(Descriptors.MolWt(m),4),
                "logp_estimate":round(Crippen.MolLogP(m),3) if charge==0 and len(Chem.GetMolFrags(m))==1 and any(a.GetAtomicNum()==6 for a in m.GetAtoms()) else None}
(OUT/"catalog.json").write_text(json.dumps({"generator":f"RDKit {rdBase.rdkitVersion}","molecules":data},indent=2),encoding="utf-8")
# Regression: opposite specified stereoisomers are distinct, and absence stays absent.
a=Chem.MolFromSmiles(data["Lactic acid (stereo A)"]["smiles"])
b=Chem.MolFromSmiles(data["Lactic acid (stereo B)"]["smiles"])
u=Chem.MolFromSmiles(data["Lactic acid (unassigned)"]["smiles"])
assert Chem.FindMolChiralCenters(a,includeUnassigned=True)[0][1] != Chem.FindMolChiralCenters(b,includeUnassigned=True)[0][1]
assert Chem.FindMolChiralCenters(u,includeUnassigned=True)[0][1]=="?"
assert data["Phenolate"]["charge"] == -1 and data["Phenol"]["charge"] == 0
assert "carbonyl alpha-H" in data["Acetone"]["groups"] and "carbonyl alpha-H" not in data["Benzaldehyde"]["groups"]
print("Structures generated:",len(data),"; chirality, charge, and functional-group fixtures passed")



