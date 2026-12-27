 //! Organic molecular-family equilibria at imposed aqueous pH.
 //! Each species has an affine log10 statistical weight; the same packed
 //! coefficients are consumed by the GPU. No kinetic or synthesis prediction.
pub const MAX_FORMS: usize = 7;
#[derive(Clone, Copy, Debug)]
pub struct Form {
    pub name: &'static str,
    pub charge: i32,
    pub slope: f64,
    pub intercept: f64,
}
impl Form {
    pub const fn new(name: &'static str, charge:i32, slope:f64, intercept:f64)->Self {
        Self{name,charge,slope,intercept}
    }
}
#[derive(Debug)]
pub struct Family {
    pub name:&'static str, pub smiles:&'static str, pub groups:&'static str,
    pub note:&'static str, pub forms:&'static [Form],
}
const PHENOL: &[Form] = &[Form::new("Phenol",0,0.,0.),Form::new("Phenolate",-1,1.,-9.99)];
// NIST recommended values at I=0.1 M; H5 is approximate. H6 omitted (pH >= 2.5).
const EDTA: &[Form] = &[
    Form::new("H5Y+",1,-1.,1.5),
    Form::new("H4Y",0,0.,0.),
    Form::new("H3Y-", -1,1.,-2.00),
    Form::new("H2Y2-", -2,2.,-4.69),
    Form::new("HY3-", -3,3.,-10.82),
    Form::new("Y4-", -4,4.,-21.01),
];
const ACETONE:&[Form]=&[Form::new("Keto",0,0.,0.),Form::new("Enol",0,0.,-8.33),Form::new("Enolate",-1,1.,-19.27)];
// Bunting/Kanter: K_enol = 0.087, pKa(enol)=9.51. log10(.087)=-1.060480747.
const EAA:&[Form]=&[Form::new("Keto",0,0.,0.),Form::new("Enol",0,0.,-1.060480747),Form::new("Enolate",-1,1.,-10.570480747)];
const BENZALDEHYDE:&[Form]=&[Form::new("Aldehyde",0,0.,0.)];
// NECTAR nickel-glycine intercalibration: approximate stepwise pKas 2.42, 9.65.
const GLYCINE:&[Form]=&[Form::new("Cation",1,0.,0.),Form::new("Zwitterion",0,1.,-2.42),Form::new("Anion",-1,2.,-12.07)];
pub const FAMILIES:&[Family]=&[
    Family{name:"Phenol",smiles:"Oc1ccccc1",groups:"Phenolic OH · weak acid",note:"pKa 9.99; bulk water. Phenolate is the conjugate base.",forms:PHENOL},
    Family{name:"EDTA",smiles:"O=C(O)CN(CC(=O)O)CCN(CC(=O)O)CC(=O)O",groups:"4 carboxyl groups · 2 tertiary amines",note:"Stepwise pKa 1.5, 2.00, 2.69, 6.13, 10.19; free ligand only. H5 approximate; H6 omitted.",forms:EDTA},
    Family{name:"Acetone",smiles:"CC(=O)C",groups:"Ketone · alpha H · solvent",note:"pKE 8.33; keto pKa 19.27. Trace enolate in aqueous base.",forms:ACETONE},
    Family{name:"Ethyl acetoacetate",smiles:"CC(=O)CC(=O)OCC",groups:"Beta-keto ester · alpha H",note:"Enol/keto ratio 0.087; enol pKa 9.51. Hydrolysis and reaction rates excluded.",forms:EAA},
    Family{name:"Benzaldehyde",smiles:"O=Cc1ccccc1",groups:"Aromatic aldehyde · no alpha H",note:"No ordinary enolization. Carbonyl reaction partner; no reaction-rate prediction.",forms:BENZALDEHYDE},
    Family{name:"Glycine",smiles:"NCC(=O)O",groups:"Primary amine · carboxyl",note:"pKa 2.42, 9.65; zwitterionic neutral-charge form.",forms:GLYCINE},
];
/// Normalized species fractions. Numerically stable even for tiny populations.
pub fn fractions(forms:&[Form], ph:f64)->Option<[f64;MAX_FORMS]> {
    if !ph.is_finite() || forms.is_empty() || forms.len()>MAX_FORMS {return None;}
    let mut out=[0.;MAX_FORMS];
    let peak=forms.iter().map(|f| f.slope*ph+f.intercept).fold(f64::NEG_INFINITY,f64::max);
    let mut sum=0.;
    for (i,f) in forms.iter().enumerate(){out[i]=10f64.powf(f.slope*ph+f.intercept-peak);sum+=out[i];}
    for x in &mut out {*x/=sum;}
    Some(out)
}
pub fn mean_charge(forms:&[Form],p:&[f64;MAX_FORMS])->f64 {
    forms.iter().zip(p).map(|(f,x)| f.charge as f64*x).sum()
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test] fn phenol_midpoint_and_reversal(){
        let a=fractions(PHENOL,9.99).unwrap();assert!((a[1]-0.5).abs()<1e-12);
        assert!(fractions(PHENOL,7.).unwrap()[0]>0.998);
        assert!(fractions(PHENOL,12.).unwrap()[1]>0.99);
    }
    #[test] fn edta_reference_step_ratios(){
        let a=fractions(EDTA,6.13).unwrap();assert!((a[3]/a[4]-1.).abs()<1e-12);
        let b=fractions(EDTA,10.19).unwrap();assert!((b[4]/b[5]-1.).abs()<1e-12);
        assert!(fractions(EDTA,12.).unwrap()[5]>0.98);
        assert!(mean_charge(EDTA,&fractions(EDTA,12.).unwrap())< -3.98);
    }
    #[test] fn measured_acetone_and_ethyl_acetoacetate(){
        let a=fractions(ACETONE,7.).unwrap();
        assert!((a[1]/a[0]-4.6773514e-9).abs()<1e-16);
        let e=fractions(EAA,7.).unwrap();
        assert!((e[1]/e[0]-0.087).abs()<1e-9);
        // Independent HPLC reference K=0.055; literature disagreement ~1.6x.
        assert!((e[1]/e[0]-0.055).abs()<0.04);
        assert!(a[2]<e[2]);
    }
    #[test] fn glycine_and_non_enolizable(){
        assert!(fractions(GLYCINE,6.).unwrap()[1]>0.999);
        assert!(fractions(GLYCINE,12.).unwrap()[2]>0.99);
        assert_eq!(fractions(BENZALDEHYDE,12.).unwrap()[0],1.);
    }
    #[test] fn all_families_sum_and_finite(){
        for f in FAMILIES {let mut prior=f64::INFINITY;for i in 0..=1150 {
            let p=fractions(f.forms,2.5+i as f64*0.01).unwrap();
            assert!((p.iter().sum::<f64>()-1.).abs()<1e-12);
            assert!(p.iter().all(|v|v.is_finite()&&*v>=0.));
            let q=mean_charge(f.forms,&p);assert!(q<=prior+1e-12);prior=q;
        }}
    }
}

