//! Coarse solid-body transport for benign tracer demonstrations.
//! The equal-capacity lattice tracks a passive tracer in normalized inventory
//! units. Boundary reservoirs and solid cells are separate phases. This is
//! not a model of load-bearing strength, fracture, or real metal damage.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MaterialPhase { Liquid, Solid }

#[derive(Clone, Debug)]
pub struct SolidContactGrid {
    shape: [usize; 3],
    cells: Vec<f64>,
    reservoir: f64,
    reservoir_capacity: f64,
    edges: Vec<(usize, usize)>,
    contacts: Vec<usize>,
}
impl SolidContactGrid {
    /// Contact is the exposed x=0 surface, with a finite homogeneous liquid
    /// reservoir. Coefficients and inventories here are normalized, not SI.
    pub fn new(shape: [usize; 3], liquid_capacity: f64, tracer: f64) -> Option<Self> {
        if shape.iter().any(|&v| v == 0 || v > 32) || !liquid_capacity.is_finite()
            || liquid_capacity <= 0. || !tracer.is_finite() || !(0. ..=liquid_capacity).contains(&tracer) {
            return None;
        }
        let [nx, ny, nz] = shape;
        let ix = |x, y, z| x + nx * (y + ny * z);
        let mut edges = Vec::new();
        let mut contacts = Vec::new();
        for z in 0..nz { for y in 0..ny { for x in 0..nx {
            let i = ix(x, y, z);
            if x == 0 { contacts.push(i); }
            if x+1 < nx { edges.push((i, ix(x+1,y,z))); }
            if y+1 < ny { edges.push((i, ix(x,y+1,z))); }
            if z+1 < nz { edges.push((i, ix(x,y,z+1))); }
        }}}
        Some(Self { shape, cells: vec![0.; nx*ny*nz], reservoir: tracer, reservoir_capacity: liquid_capacity, edges, contacts })
    }
    pub fn shape(&self) -> [usize; 3] { self.shape }
    pub fn cells(&self) -> &[f64] { &self.cells }
    pub fn inventory(&self, phase: MaterialPhase) -> f64 {
        match phase { MaterialPhase::Liquid => self.reservoir, MaterialPhase::Solid => self.cells.iter().sum() }
    }
    /// Symmetric bounded pair exchange. Both endpoint inventories are updated
    /// together; concentration cannot overshoot either endpoint and no tracer
    /// enters the solid except across its declared contact surface.
    fn exchange(a: &mut f64, ac: f64, b: &mut f64, bc: f64, fraction: f64) {
        let equilibrium_transfer = (*a/ac - *b/bc) / (1./ac + 1./bc);
        let transfer = equilibrium_transfer * fraction;
        *a -= transfer; *b += transfer;
    }
    /// A generic deterministic passive transport step with no material-specific
    /// damage rates. Each edge is visited once, CPU O(N), zero allocations.
    pub fn advance(&mut self, internal_fraction: f64, contact_fraction: f64) {
        if !internal_fraction.is_finite() || !contact_fraction.is_finite() { return; }
        let internal = internal_fraction.clamp(0., 1.);
        let contact = contact_fraction.clamp(0., 1.);
        for &(i,j) in &self.edges {
            let (left,right) = self.cells.split_at_mut(j);
            Self::exchange(&mut left[i],1.,&mut right[0],1.,internal);
        }
        for &i in &self.contacts {
            Self::exchange(&mut self.reservoir,self.reservoir_capacity,&mut self.cells[i],1.,contact);
        }
    }
}
/// An explicitly non-physical storyboard slider, separate from the tracer
/// solver. Its normalized stage orders a conceptual educational illustration;
/// it has no conversion to experimental time, concentrations, or strength.
#[derive(Clone, Debug, Default)]
pub struct GrainStoryboard {
    progress: f64,
    running: bool,
}
impl GrainStoryboard {
    pub fn start(&mut self) { self.running = true; }
    pub fn play(&mut self, frame_fraction: f64) {
        if self.running && frame_fraction.is_finite() {
            self.progress = (self.progress + frame_fraction.max(0.)).min(1.);
            if self.progress == 1. { self.running = false; }
        }
    }
    pub fn progress(&self) -> f64 { self.progress }
    pub fn running(&self) -> bool { self.running }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test] fn finite_contact_conserves_tracer() {
        let mut g=SolidContactGrid::new([12,8,4],32.,28.).unwrap();
        for _ in 0..1000 { g.advance(0.1,0.2); }
        assert!((g.inventory(MaterialPhase::Solid)+g.inventory(MaterialPhase::Liquid)-28.).abs()<1e-10);
        assert!(g.cells().iter().all(|&x| (0. ..=1.).contains(&x)));
        assert!(g.inventory(MaterialPhase::Liquid)>=0.);
    }
    #[test] fn only_contact_surface_and_no_leakage() {
        let mut g=SolidContactGrid::new([4,3,2],8.,5.).unwrap();
        g.advance(0.2,0.);
        assert_eq!(g.inventory(MaterialPhase::Solid),0.);
        g.advance(0.2,0.5);
        for (i,&v) in g.cells().iter().enumerate() { assert_eq!(v>0.,i%4==0); }
        let before=g.inventory(MaterialPhase::Liquid);
        for _ in 0..15 { g.advance(0.2,0.); }
        assert_eq!(before,g.inventory(MaterialPhase::Liquid));
        assert!(g.cells()[1]>0.);
    }
    #[test] fn identical_steps_are_deterministic() {
        let mut a=SolidContactGrid::new([6,3,2],4.,2.).unwrap();
        let mut b=a.clone();
        for _ in 0..500 {a.advance(0.2,0.1);b.advance(0.2,0.1);}
        assert_eq!(a.cells(),b.cells());
        assert_eq!(a.reservoir,b.reservoir);
        assert_eq!(a.shape(),[6,3,2]);
    }
    #[test] fn playback_has_no_transport_or_strength_conversion() {
        let mut a=GrainStoryboard::default();
        a.play(0.5);assert_eq!(a.progress(),0.);
        a.start();a.play(0.25);assert_eq!(a.progress(),0.25);
        a.play(f64::NAN);a.play(-1.);assert_eq!(a.progress(),0.25);
        a.play(0.75);assert_eq!(a.progress(),1.);assert!(!a.running());
    }
    #[test] #[ignore="manual performance benchmark"] fn benchmark_contact_grid() {
        let mut g=SolidContactGrid::new([16,16,8],32.,16.).unwrap();
        let t=std::time::Instant::now();
        for _ in 0..1000 {g.advance(0.1,0.2);std::hint::black_box(&g);}
        println!("solid grid 2048 cells, 1000 steps: {:?}",t.elapsed());
    }
}
