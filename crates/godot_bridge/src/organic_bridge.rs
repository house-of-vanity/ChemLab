use chemlab_sim::chemistry::organic::{fractions,mean_charge,FAMILIES,MAX_FORMS};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct OrganicEquilibrium {base:Base<RefCounted>}
#[godot_api]
impl IRefCounted for OrganicEquilibrium {
    fn init(base:Base<RefCounted>)->Self{Self{base}}
}
#[godot_api]
impl OrganicEquilibrium {
    #[func] fn family_count(&self)->i32{FAMILIES.len() as i32}
    #[func] fn family_info(&self,index:i32)->PackedStringArray{
        let Some(f)=FAMILIES.get(index as usize) else{return PackedStringArray::new()};
        let mut r=PackedStringArray::new();
        for s in [f.name,f.smiles,f.groups,f.note]{r.push(s);}
        for s in f.forms {r.push(s.name);}
        r
    }
    // Per family: count, then 7 triplets (slope, intercept, charge). 
    #[func] fn coefficients(&self)->PackedFloat32Array{
        let mut r=Vec::new();
        for f in FAMILIES {
            r.push(f.forms.len() as f32);
            for j in 0..MAX_FORMS{
                if let Some(s)=f.forms.get(j){r.extend([s.slope as f32,s.intercept as f32,s.charge as f32]);}
                else {r.extend([0.,0.,0.]);}
            }
        }
        PackedFloat32Array::from(r.as_slice())
    }
    // Row-major [pH scenario, family, 7 fractions + mean charge].
    #[func] fn evaluate(&self,phs:PackedFloat32Array)->PackedFloat32Array{
        let mut r=Vec::with_capacity(phs.len()*FAMILIES.len()*(MAX_FORMS+1));
        for ph in phs.as_slice(){for f in FAMILIES {
            let Some(p)=fractions(f.forms,*ph as f64) else{return PackedFloat32Array::new()};
            r.extend(p.map(|x|x as f32));r.push(mean_charge(f.forms,&p) as f32);
        }}
        PackedFloat32Array::from(r.as_slice())
    }

    #[func] fn mixture_constants(&self)->PackedFloat32Array{
        PackedFloat32Array::from(chemlab_sim::chemistry::organic::MIX_CONSTANTS.map(|x|x as f32).as_slice())
    }
    #[func] fn evaluate_mixture(&self,mut phs:PackedFloat32Array,x:PackedFloat32Array)->PackedFloat32Array{
        if phs.is_empty(){return PackedFloat32Array::new();}
        let vals:Vec<f64>=x.as_slice().iter().map(|v|*v as f64).collect();
        let Some(state)=chemlab_sim::chemistry::organic::mixture_state(&vals) else{return PackedFloat32Array::new()};
        let n=phs.len();phs[n-1]=state[0] as f32;
        let mut r=self.evaluate(phs);
        r.extend_array(&PackedFloat32Array::from(state.map(|v|v as f32).as_slice()));
        r
    }
}


