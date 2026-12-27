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


/// Common packed constants for CPU and GPU equilibrium. pKa values of the
/// organic families remain their measured 25 C references.
pub const MIX_CONSTANTS: [f64; 29] = [
    super::aqueous::KW_REFERENCE, 55_800., crate::atmosphere::IDEAL_GAS_R_J_MOL_K, 298.15,
    crate::gas_exchange::HENRY_CO2_REF_MOL_KG_BAR * 1e-5, crate::gas_exchange::HENRY_CO2_TEMP_K,
    6.345, (6.269-6.345)/25., 10.329, (10.169-10.329)/25.,
    crate::atmosphere::DRY_AIR_MOLE_FRACTIONS[0], crate::atmosphere::DRY_AIR_MOLE_FRACTIONS[1],
    crate::atmosphere::DRY_AIR_MOLE_FRACTIONS[2], crate::atmosphere::DRY_AIR_MOLE_FRACTIONS[3],
    6.20963, 2354.731, 7.559, 350., crate::optics::BROMOTHYMOL_BLUE_PKA, 2.5, 14., 647.096, 22064., -7.85951783, 1.84408259, -11.7866497, 22.6807411, -15.9618719, 1.80122502,
];
pub const MIX_INPUTS:usize=9+6;
pub const MIX_OUTPUTS:usize=15;
// input: T C, initial dry air kPa at 25 C, air enabled, buffered, target pH,
// water mL, strong acid/base mmol, trace indicator mmol, family totals mmol.
pub fn mixture_state(x:&[f64])->Option<[f64;MIX_OUTPUTS]> {
    if x.len()!=MIX_INPUTS || x.iter().any(|v|!v.is_finite())
        || !(20. ..=35.).contains(&x[0]) || !(0. ..=200.).contains(&x[1])
        || !(50. ..=250.).contains(&x[5]) || x[6..].iter().any(|v|*v<0.){return None;}
    let c=MIX_CONSTANTS;
    let tk=x[0]+273.15;
    let kw=c[0]*(-c[1]/c[2]*(1./tk-1./c[3])).exp();
    let kh=c[4]*(c[5]*(1./tk-1./c[3])).exp();
    let k1=10f64.powf(-(c[6]+c[7]*(x[0]-25.)));
    let k2=10f64.powf(-(c[8]+c[9]*(x[0]-25.)));
    let vol_l=x[5]/1000.;
    let gas_cap=(c[17]-x[5])*1e-6/(c[2]*tk);
    let dry_pa=if x[2]>0.5 {x[1]*1000.*tk/c[3]}else{0.};
    let carbon_total=dry_pa*c[13]*gas_cap;
    let tau=1.-tk/c[21]; let vapor_kpa=c[22]*(c[21]/tk*(c[23]*tau+c[24]*tau.powf(1.5)+c[25]*tau.powi(3)+c[26]*tau.powf(3.5)+c[27]*tau.powi(4)+c[28]*tau.powf(7.5))).exp();
    let carbon=|ph:f64|{
        let h=10f64.powf(-ph);
        let r1=k1/h;let r2=r1*k2/h;
        let p=carbon_total/(gas_cap+kh*vol_l*(1.+r1+r2));
        [p,kh*p,kh*p*r1,kh*p*r2]
    };
    let indicator=|ph:f64|1./(1.+10f64.powf(c[18]-ph));
    let residual=|ph:f64|{
        let h=10f64.powf(-ph);let co=carbon(ph);
        let mut q=h-kw/h+(x[7]-x[6])/x[5]-co[2]-2.*co[3]-x[8]/x[5]*indicator(ph);
        for (i,f) in FAMILIES.iter().enumerate(){q+=x[9+i]/x[5]*mean_charge(f.forms,&fractions(f.forms,ph).unwrap());}
        q
    };
    let mut lo=c[19];let mut hi=c[20];let mut status=0.;
    let ph=if x[3]>0.5 {x[4].clamp(lo,hi)}else if residual(lo)<0. {status=-1.;lo}else if residual(hi)>0. {status=1.;hi}else{
        for _ in 0..56 {let mid=(lo+hi)*0.5;if residual(mid)>0.{lo=mid}else{hi=mid}}
        (lo+hi)*0.5
    };
    let co=carbon(ph);
    Some([ph,residual(ph),status,kw,
        (dry_pa*(1.-c[13])+co[0])/1000.+vapor_kpa,
        vapor_kpa,dry_pa*c[10]/1000.,co[0]/1000.,
        co[1]*vol_l*1000.,co[2]*vol_l*1000.,co[3]*vol_l*1000.,
        co[0]*gas_cap*1000.,dry_pa*c[11]/1000.,dry_pa*c[12]/1000.,indicator(ph)])
}
#[cfg(test)]
mod mixture_tests{
    use super::*;
    fn sample()->[f64;MIX_INPUTS]{let mut x=[0.;MIX_INPUTS];x[0]=25.;x[1]=101.325;x[4]=7.;x[5]=100.;x}
    #[test]fn pure_water_and_thermal_reference(){
        let mut x=sample();let s=mixture_state(&x).unwrap();assert!((s[0]-7.).abs()<1e-10);assert!((s[5]-3.17).abs()<0.04);
        x[0]=35.;let w=mixture_state(&x).unwrap();assert!(w[0]<s[0] && w[5]>s[5]);assert!((w[0]-6.84).abs()<0.03);
    }
    #[test]fn air_carbon_balance_and_pressure(){
        let mut x=sample();x[2]=1.;let s=mixture_state(&x).unwrap();
        let expect=x[1]*1000.*MIX_CONSTANTS[13]*(350.-x[5])*1e-6/(MIX_CONSTANTS[2]*298.15)*1000.;
        assert!((s[8]+s[9]+s[10]+s[11]-expect).abs()<1e-12);
        assert!(s[0]<7. && s[0]>5.5 && s[1].abs()<1e-12);
        assert!((s[4]-(s[5]+s[6]+s[7]+s[12]+s[13])).abs()<1e-10);
        x[2]=0.;let e=mixture_state(&x).unwrap();assert_eq!(e[11],0.);assert_eq!(e[8],0.);assert!((e[4]-e[5]).abs()<1e-12);
    }
    #[test]fn virtual_charge_and_mixed_families(){
        let mut x=sample();x[14]=0.1;let g=mixture_state(&x).unwrap();assert!((g[0]-6.366320074).abs()<1e-7);
        x[9]=0.1;x[7]=0.05;let b=mixture_state(&x).unwrap();assert!(b[0]>g[0]&&b[1].abs()<1e-10);
        x[6]=0.05;let n=mixture_state(&x).unwrap();assert!(n[0]<b[0]&&n[1].abs()<1e-10);
        assert!(x[9]==0.1&&x[14]==0.1);
    }
    #[test]fn imposed_ph_and_domain(){
        let mut x=sample();x[3]=1.;x[4]=9.99;let q=mixture_state(&x).unwrap();assert_eq!(q[0],9.99);
        x[3]=0.;x[6]=2.;let q=mixture_state(&x).unwrap();assert_eq!(q[2],-1.);
        x[0]=99.;assert!(mixture_state(&x).is_none());
    }
}


