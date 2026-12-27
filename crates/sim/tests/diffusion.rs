use chemlab_sim::diffusion::*;
#[test]
fn one_dimensional_brownian_packet_matches_einstein_variance() {
    // Real closed one-dimensional uniform medium, no walls reached.
    // The independent analytic benchmark is <x^2> = 2 D t.
    let d = 1e-9;
    let dx = 0.0001;
    let dt = 0.1;
    let n = 401;
    let center = n / 2;
    let mut x = vec![0.;n];
    let mut next = x.clone();
    x[center] = 1.;
    let f = explicit_fraction(d,dt,dx);
    for _ in 0..1000 {
        next.copy_from_slice(&x);
        for i in 0..n-1 {
            let flux=face_flux(f,1.,x[i],x[i+1]);
            next[i]-=flux; next[i+1]+=flux;
        }
        std::mem::swap(&mut x,&mut next);
    }
    assert!((x.iter().sum::<f64>()-1.).abs()<1e-12);
    assert!(x.iter().all(|v| *v>=0.));
    let variance=x.iter().enumerate().map(|(i,v)| v*((i as f64-center as f64)*dx).powi(2)).sum::<f64>();
    assert!((variance/(2.*d*100.)-1.).abs()<1e-10);
    assert!((variance.sqrt()-rms_axis_m(d,100.)).abs()<1e-12);
}
#[test]
fn exact_pair_exchange_composes_and_does_not_overshoot() {
    let d=1e-9; let dx=0.005;
    let f=pair_fraction(d,1000.,dx);
    let half=pair_fraction(d,500.,dx);
    assert!((1.-2.*f-(1.-2.*half).powi(2)).abs()<1e-12);
    assert!(pair_fraction(d,1e12,dx)<=0.5);
}

#[test]
fn parameterized_dense_cpu_stencil_blocks_mask_and_conserves_scalar() {
    let mut mask=vec![1;60];let mut q=vec![0.;60];q[21]=1.;
    for z in 0..4 {for y in 0..3 {mask[2+5*(y+3*z)]=0;}}
    let out=scalar_grid_steps([5,3,4],&mask,&q,0.1,100).unwrap();
    assert!(out.iter().enumerate().all(|(i,&v)|v>=0. && (i%5<2 || v==0.)));
    assert!((out.iter().map(|&v|v as f64).sum::<f64>()-1.).abs()<1e-6);
}
