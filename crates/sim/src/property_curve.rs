//! A small allocation-free interpolation kernel for source-backed property
//! tables. Unit, provenance, independent variable and validity domain belong
//! to the owning registry record. Unknown remains None, never extrapolated.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Interpolation { Linear, LogReciprocal }

pub fn interpolate_rows<T,F>(x:f64,rows:&[T],point:F,mode:Interpolation)->Option<f64>
where F:Fn(&T)->Option<(f64,f64)> {
    if !x.is_finite()||rows.len()<2{return None;}
    let valid=|p:(f64,f64)|p.0.is_finite()&&p.1.is_finite()&&
        (mode==Interpolation::Linear || (p.0>0.&&p.1>0.));
    let mut previous=point(rows.first()?)?;
    if !valid(previous)||x<previous.0{return None;}
    let mut result=None;
    // Validate the entire table before returning a value (including the
    // unqueried suffix, so malformed data cannot masquerade as valid).
    for row in &rows[1..]{
        let next=point(row)?;
        if !valid(next)||next.0<=previous.0{return None;}
        if (previous.0..=next.0).contains(&x){
            result=Some(match mode{
                Interpolation::Linear=>{
                    let f=(x-previous.0)/(next.0-previous.0);
                    previous.1+f*(next.1-previous.1)
                }
                Interpolation::LogReciprocal=>{
                    let f=(1./x-1./previous.0)/(1./next.0-1./previous.0);
                    (previous.1.ln()+f*(next.1.ln()-previous.1.ln())).exp()
                }
            });
        }
        previous=next;
    }
    result.filter(|y|y.is_finite())
}

#[cfg(test)]
mod tests{
    use super::*;
    #[test]fn interpolation_has_units_agnostic_bounded_limits(){
        let points=[(300.,1.),(400.,9.),(500.,20.)];
        assert_eq!(interpolate_rows(350.,&points,|p|Some(*p),Interpolation::Linear),Some(5.));
        assert_eq!(interpolate_rows(300.,&points,|p|Some(*p),Interpolation::Linear),Some(1.));
        assert_eq!(interpolate_rows(500.,&points,|p|Some(*p),Interpolation::Linear),Some(20.));
        assert_eq!(interpolate_rows(299.,&points,|p|Some(*p),Interpolation::Linear),None);
        let x=2./(1./300.+1./400.);
        assert!((interpolate_rows(x,&points,|p|Some(*p),Interpolation::LogReciprocal).unwrap()-3.).abs()<1e-12);
        assert_eq!(interpolate_rows(350.,&[(300.,1.),(400.,9.),(399.,10.)],|p|Some(*p),Interpolation::Linear),None);
        assert_eq!(interpolate_rows(350.,&[(300.,1.),(400.,0.)],|p|Some(*p),Interpolation::LogReciprocal),None);
    }
}
