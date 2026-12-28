//! Abstract, dimensionless reaction-diffusion demonstration; not a predictor
//! for real substances. No connection to the real chemical reaction ledger.
pub const WIDTH: usize = 24;
pub const HEIGHT: usize = 12;
const LEN: usize = WIDTH * HEIGHT;
const BULK: i128 = 1_000_000_000_000;
#[derive(Clone)]
pub struct KineticDemo {
    cells: Vec<[i128; 3]>,
    edges: Vec<(usize, usize)>,
    rng: u64,
    rate: f64,
    pub ticks: usize,
    pub checked: usize,
    pub stirring: bool,
    initial: [i128; 2],
}
impl KineticDemo {
    pub fn new(mode: usize) -> Self {
        let mut cells=vec![[0;3];LEN];
        let mut edges=Vec::new();
        for y in 0..HEIGHT { for x in 0..WIDTH {
            let i=y*WIDTH+x;
            if x+1<WIDTH {edges.push((i,i+1));}
            if y+1<HEIGHT {edges.push((i,i+WIDTH));}
            if mode==2 {
                if y>=HEIGHT/2 {cells[i][1]=BULK;}
            } else {
                if y<3 && (3..21).contains(&x) {cells[i][0]=BULK;}
                if y>=HEIGHT-3 && (3..21).contains(&x) {cells[i][1]=BULK;}
            }
        }}
        // Checkerboard passes: each face pass is disjoint; no traversal-order
        // shortcut through an entire column during a single tick.
        edges.sort_unstable_by_key(|&(a,b)| if b==a+1 {a%WIDTH%2} else {2+(a/WIDTH)%2});
        if mode==2 { cells[WIDTH+WIDTH/2][0]=128; }
        // Synthetic examples: same scale, no real reagent identities or units.
        // Fixed fictional N,E,s_N solely illustrate the logarithmic relation.
        // Real literature records are independently stored and never evaluated here.
        let rate=if mode==3 {0.0} else {
            let (n,e,s_n)=(1.0,if mode==1 {-2.0}else{-1.0},1.0);
            0.18*10.0_f64.powf(s_n*(n+e))
        };
        let initial=[cells.iter().map(|q|q[0]).sum(),cells.iter().map(|q|q[1]).sum()];
        Self{cells,edges,rng:0x9e3779b97f4a7c15,rate,ticks:0,checked:0,stirring:false,initial}
    }
    fn random(&mut self)->f64{
        self.rng^=self.rng<<13;self.rng^=self.rng>>7;self.rng^=self.rng<<17;
        (self.rng>>11) as f64 / (1_u64<<53) as f64
    }
    fn round(&mut self,v:f64)->i128 {
        let q=v.floor();
        q as i128 + if self.random()<v-q {1} else {0}
    }
    pub fn step(&mut self, steps:usize){
        for _ in 0..steps.min(64){
            // Closed boundary, adjacent equal-volume face exchange only.
            // Integer stochastic rounding conserves every unit and prevents
            // sub-quantum gradients from being permanently rounded to zero.
            for j in 0..self.edges.len(){
                let (a,b)=self.edges[j];
                for k in 0..3 {
                    let delta=self.cells[a][k]-self.cells[b][k];
                    if delta==0 {continue;}
                    // Effective dispersion is a visual teaching proxy for
                    // stirring, stronger near the bottom. No real flow speed.
                    let depth=(a/WIDTH+b/WIDTH) as f64/(2*(HEIGHT-1)) as f64;
                    let fraction=if self.stirring {0.25+0.20*depth}else{0.125};
                    let amount=self.round(delta.unsigned_abs() as f64 * fraction).min(delta.abs());
                    let signed=if delta<0 {-amount}else{amount};
                    self.cells[a][k]-=signed;self.cells[b][k]+=signed;
                }
            }
            self.checked=0;
            if self.rate>0.0 {
                for i in 0..LEN {
                    let [a,b,_]=self.cells[i];
                    if a==0 || b==0 {continue;}
                    self.checked+=1;
                    // Demonstration kinetics in normalized model units.
                    let q=self.round(a.min(b) as f64 * -(-self.rate*(a.max(b) as f64/BULK as f64)).exp_m1()).min(a.min(b));
                    self.cells[i][0]-=q;self.cells[i][1]-=q;self.cells[i][2]+=q;
                }
            }
            self.ticks+=1;
        }
    }
    pub fn totals(&self)->[i128;3] {std::array::from_fn(|k|self.cells.iter().map(|c|c[k]).sum())}
    pub fn conserved(&self)->bool {let [a,b,c]=self.totals();[a+c,b+c]==self.initial}
    pub fn pixels(&self)->Vec<f32>{
        // Separate display normalization makes a trace inventory visible.
        let a_scale=(self.initial[0] as f64/30.).max(1.);
        let b_scale=(self.initial[1] as f64/30.).max(1.);
        self.cells.iter().flat_map(|c| [(c[0] as f64/a_scale).sqrt().min(1.) as f32,(c[1] as f64/b_scale).sqrt().min(1.) as f32,(c[2] as f64/a_scale.min(b_scale)).sqrt().min(1.) as f32]).collect()
    }
    pub fn rate(&self)->f64 {self.rate}
}
#[cfg(test)]
mod tests{
    use super::*;
    #[test] fn exact_balance_and_trace() {
        for mode in 0..4 {
            let mut w=KineticDemo::new(mode);
            for _ in 0..100 {w.step(32);assert!(w.conserved());assert!(w.cells.iter().flatten().all(|n|*n>=0));}
            let [a,_,c]=w.totals();
            if mode==3 {assert_eq!(c,0);assert_eq!(w.checked,0);} else {assert!(c>0);}
            if mode==2 {assert_eq!(a+c,128);assert!(c>64);}
        }
    }
    #[test] fn local_contact_first(){let mut w=KineticDemo::new(0);w.step(1);assert_eq!(w.totals()[2],0);w.step(64);assert!(w.totals()[2]>0);}
    #[test] fn stirring_accelerates_contact(){
        let mut still=KineticDemo::new(0);
        let mut stirred=still.clone();
        stirred.stirring=true;
        still.step(24);stirred.step(24);
        assert!(still.conserved() && stirred.conserved());
        assert!(stirred.totals()[2]>still.totals()[2]);
    }
    #[test] fn fast_vs_slow(){let mut a=KineticDemo::new(0);let mut b=KineticDemo::new(1);a.step(64);b.step(64);assert!(a.totals()[2]>b.totals()[2]);}
}
