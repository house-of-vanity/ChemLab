//! Coarse-grained Brownian transport (Fick law). Amounts cross only the
//! accessible faces supplied by each geometry. D belongs to a species/phase,
//! never to the renderer or the clock. See docs/diffusion.md.
#[inline]
pub fn explicit_fraction(d_m2_s: f64, dt_s: f64, distance_m: f64) -> f64 {
    d_m2_s * dt_s / (distance_m * distance_m)
}
/// Exact symmetric two-compartment exchange for equal accessible volumes.
#[inline]
pub fn pair_fraction(d_m2_s: f64, dt_s: f64, distance_m: f64) -> f64 {
    -(-2. * explicit_fraction(d_m2_s, dt_s, distance_m)).exp_m1() * 0.5
}
/// Conservative signed face transfer (positive from A to B).
#[inline]
pub fn face_flux(fraction: f64, accessible_volume: f64, a_concentration: f64, b_concentration: f64) -> f64 {
    fraction * accessible_volume * (a_concentration - b_concentration)
}
/// RMS displacement in one spatial direction for a uniform medium.
pub fn rms_axis_m(d_m2_s: f64, time_s: f64) -> f64 {
    (2. * d_m2_s * time_s).sqrt()
}

/// Parameterized dense scalar reference, matching the GPU stencil. A fixed
/// mask closes faces, not just individual cells. Equal-volume, explicit Fick
/// diffusion: caller chooses stable nondimensional coefficient <= 1/6.
pub fn scalar_grid_steps(dims:[usize;3], mask:&[i32], initial:&[f32], k:f32, steps:usize)->Option<Vec<f32>> {
    let [nx,ny,nz]=dims;
    let plane=nx.checked_mul(ny)?;let n=plane.checked_mul(nz)?;
    if n==0 || initial.len()!=n || mask.len()!=n || !k.is_finite() || !(0. ..=1./6.).contains(&k)
        || initial.iter().any(|q| !q.is_finite() || *q<0.) {return None;}
    let mut a=initial.to_vec();let mut b=vec![0.;n];
    for _ in 0..steps {
        for z in 0..nz { for y in 0..ny { for x in 0..nx {
            let i=x+nx*y+plane*z;
            if mask[i]==0 {b[i]=0.;continue;}
            let delta=|j:usize| if mask[j]==0 {0.} else {a[j]-a[i]};
            let mut flux=0.;
            if x>0{flux+=delta(i-1);} if x+1<nx{flux+=delta(i+1);}
            if y>0{flux+=delta(i-nx);} if y+1<ny{flux+=delta(i+nx);}
            if z>0{flux+=delta(i-plane);} if z+1<nz{flux+=delta(i+plane);}
            b[i]=(a[i]+k*flux).max(0.);
        }}}
        std::mem::swap(&mut a,&mut b);
    }
    Some(a)
}
