use chemlab_sim::{flask_profile, FlaskPair};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct ChemWorld {
    base: Base<RefCounted>,
    pair: FlaskPair,
}
#[godot_api]
impl IRefCounted for ChemWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            pair: FlaskPair::new(),
        }
    }
}
#[godot_api]
impl ChemWorld {
    #[func]
    fn reset(&mut self) {
        self.pair = FlaskPair::new();
    }
    #[func]
    fn add_water(&mut self, x: i32, z: i32, grams: f32) {
        self.pair
            .source
            .add_water(x.clamp(0, 23) as usize, z.clamp(0, 23) as usize, grams);
    }
    #[func]
    fn prepare(&mut self, dt: f32, heater: f32, cooling: f32) {
        self.pair.prepare(dt, heater, cooling);
    }
    #[func]
    fn heat_cpu(&self, dt: f32) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.source.heat_cpu(dt).as_slice())
    }
    #[func]
    fn apply_heat(&mut self, data: PackedFloat32Array) -> bool {
        self.pair.source.apply_heat(data.as_slice())
    }
    #[func]
    fn finish(&mut self, dt: f32) {
        self.pair.finish(dt);
    }
    #[func]
    fn step_cpu(&mut self, dt: f32, heater: f32, cooling: f32) {
        self.pair.step_cpu(dt, heater, cooling);
    }
    #[func]
    fn fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.source.packed().as_slice())
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.source.stats().as_slice())
    }
    #[func]
    fn surface(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.source.surface().as_slice())
    }
    #[func]
    fn vapor(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.source.vapor().as_slice())
    }
    #[func]
    fn receiver_fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.receiver.packed().as_slice())
    }
    #[func]
    fn receiver_heat_cpu(&self, dt: f32) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.receiver.heat_cpu(dt).as_slice())
    }
    #[func]
    fn receiver_apply_heat(&mut self, data: PackedFloat32Array) -> bool {
        self.pair.receiver.apply_heat(data.as_slice())
    }
    #[func]
    fn receiver_surface(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.receiver.surface().as_slice())
    }
    #[func]
    fn receiver_vapor(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.receiver.vapor().as_slice())
    }
    #[func]
    fn receiver_stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.receiver.stats().as_slice())
    }
    #[func]
    fn transfer_rate(&self) -> f32 {
        self.pair.transfer_rate
    }
    #[func]
    fn tube_vapor(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.tube.vapor().as_slice())
    }
    #[func]
    fn tube_water(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.tube.water().as_slice())
    }
    #[func]
    fn tube_stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.pair.tube.stats().as_slice())
    }
    #[func]
    fn set_tube_face_open(&mut self, face: i32, open: bool) -> bool {
        face >= 0 && self.pair.tube.set_face_open(face as usize, open)
    }
    #[func]
    fn gpu_snapshot(&mut self)->PackedFloat32Array {
        PackedFloat32Array::from(self.pair.gpu_snapshot().as_slice())
    }
    #[func]
    fn gpu_face_mask(&self)->i32 { self.pair.gpu_face_mask() as i32 }
    #[func]
    fn apply_gpu_checkpoint(&mut self,values:PackedFloat32Array,dt:f32,flow:f32)->bool {
        self.pair.apply_gpu_checkpoint(values.as_slice(),dt as f64,flow)
    }
    #[func]
    fn flask_profile(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(flask_profile().as_slice())
    }
}
use chemlab_sim::chemistry::aqueous::{AqueousWorld,LiquidMotion};
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct AcidWorld {
    base: Base<RefCounted>,
    world: AqueousWorld,
    motion: LiquidMotion,
}
#[godot_api]
impl IRefCounted for AcidWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: AqueousWorld::new(),
            motion: LiquidMotion::default(),
        }
    }
}
#[godot_api]
impl AcidWorld {
    #[func]
    fn flow_batch(&mut self, dt:f64, drive:f64, temp:f64, count:i32)->PackedFloat32Array {
        let mut modes=Vec::with_capacity(count.clamp(0,64) as usize*2);
        for _ in 0..count.clamp(0,64) {modes.extend(self.motion.advance(dt,drive,temp).map(|x|x as f32));}
        PackedFloat32Array::from(modes.as_slice())
    }
    #[func]
    fn flow_state(&self)->Vector2 {Vector2::new(self.motion.swirl as f32,self.motion.turnover as f32)}
    #[func]
    fn step_flow(&mut self, dt:f64,swirl:f64,turnover:f64) {self.world.step_flow(dt,swirl,turnover);}
    #[func]
    fn transport_height(&self)->i32 {self.world.transport_height() as i32}
    #[func]
    fn transport_fields(&self,height:i32)->PackedFloat32Array {PackedFloat32Array::from(self.world.transport_fields(height as usize).as_slice())}
    #[func]
    fn visual_fields(&self,indicator:bool)->PackedFloat32Array {
        let n=self.world.cells.len();
        let mut f=vec![0.0f32;n*(if indicator {6}else{5})];
        for (i,c) in self.world.cells.iter().enumerate() {
            if !self.world.is_active(i) || !c.wet(){continue;}
            let fill=(c.solvent_kg/chemlab_sim::chemistry::aqueous::CELL_WATER_KG).clamp(0.,1.) as f32;
            f[4*i]=fill;f[4*i+1]=c.concentration_mol_l() as f32*fill;
            f[4*i+2]=c.ph as f32*fill;f[4*i+3]=c.temperature_c as f32*fill;
            f[4*n+i]=c.sodium_concentration_mol_l() as f32*fill;
            if indicator {f[5*n+i]=chemlab_sim::optics::btb_fractions(c.ph).map_or(0.,|q|q[1] as f32)*fill;}
        }
        PackedFloat32Array::from(f.as_slice())
    }
    #[func]
    fn mobility_table(&self)->PackedFloat32Array {PackedFloat32Array::from(AqueousWorld::mobility_table().as_slice())}
    #[func]
    fn transport_constants(&self)->PackedFloat32Array {PackedFloat32Array::from(AqueousWorld::transport_constants().as_slice())}
    #[func]
    fn transport_step_limit(&self)->f32 {AqueousWorld::transport_step_limit() as f32}
    #[func]
    fn transport_plan(&self,dt:f32)->PackedFloat32Array {AqueousWorld::transport_plan(dt as f64).map_or_else(PackedFloat32Array::new,|(n,sub)|PackedFloat32Array::from([n as f32,sub as f32].as_slice()))}
    #[func]
    fn apply_transport(&mut self,values:PackedFloat32Array,dt:f32)->bool {self.world.apply_transport(values.as_slice(),dt as f64)}
    #[func]
    fn apply_resident(&mut self,values:PackedFloat32Array,dt:f32)->bool {self.world.apply_resident(values.as_slice(),dt as f64)}
    #[func]
    fn has_solid(&self)->bool {self.world.solid_base_mol()>0.}
    #[func]
    fn transport_pellets(&self)->PackedFloat32Array {PackedFloat32Array::from(self.world.transport_pellets().as_slice())}
    #[func]
    fn apply_full_resident(&mut self,values:PackedFloat32Array,particles:PackedFloat32Array,dt:f32)->bool {self.world.apply_full_resident(values.as_slice(),particles.as_slice(),dt as f64)}


    #[func]
    fn reset(&mut self) {
        self.world = AqueousWorld::new();
        self.motion=LiquidMotion::default();
    }
    #[func]
    fn add_acid(&mut self, ml: f32, x: i32, z: i32) -> f32 {
        if x < 0 || z < 0 {
            return 0.;
        }
        self.world.add_acid(ml as f64, x as usize, z as usize) as f32
    }
    #[func]
    fn add_water(&mut self, ml: f32, x: i32, z: i32) -> f32 {
        if x < 0 || z < 0 {
            return 0.;
        }
        self.world.add_water(ml as f64, x as usize, z as usize) as f32
    }
    #[func]
    fn add_base_pellet(&mut self, micromol: f32, x: i32, z: i32) -> f32 {
        if x < 0 || z < 0 {
            return 0.;
        }
        self.world
            .add_base_pellet(micromol as f64, x as usize, z as usize) as f32
    }
    #[func]
    fn passive_step(&mut self, requested_s: f32) -> f32 {
        self.world.passive_step(requested_s as f64) as f32
    }
    #[func]
    fn btb_fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.btb_fields().as_slice())
    }
    #[func]
    fn btb_probe(&self, x: i32, y: i32, z: i32) -> PackedFloat32Array {
        if x < 0 || y < 0 || z < 0 {
            return PackedFloat32Array::new();
        }
        self.world
            .probe(x as usize, y as usize, z as usize)
            .map_or_else(PackedFloat32Array::new, |v| {
                let b = chemlab_sim::optics::btb_fractions(v[0] as f64).map_or(0., |f| f[1] as f32);
                PackedFloat32Array::from([v[0], v[1], v[2], b].as_slice())
            })
    }
    #[func]
    fn sodium_fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.sodium_fields().as_slice())
    }
    #[func]
    fn base_stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.base_stats().as_slice())
    }
    #[func]
    fn pellet_fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.pellet_fields().as_slice())
    }
    #[func]
    fn step(&mut self, dt: f32, stir: f32) {
        self.world.step(dt as f64, stir as f64);
    }
    #[func]
    fn fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.fields().as_slice())
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
    #[func]
    fn probe(&self, x: i32, y: i32, z: i32) -> PackedFloat32Array {
        if x < 0 || y < 0 || z < 0 {
            return PackedFloat32Array::new();
        }
        self.world
            .probe(x as usize, y as usize, z as usize)
            .map_or_else(PackedFloat32Array::new, |v| {
                PackedFloat32Array::from(v.as_slice())
            })
    }
}
use chemlab_sim::gas::GasDiffusionWorld;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct GasWorld {
    base: Base<RefCounted>,
    world: GasDiffusionWorld,
}
#[godot_api]
impl IRefCounted for GasWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: GasDiffusionWorld::new(),
        }
    }
}
#[godot_api]
impl GasWorld {
    #[func]
    fn scalar_ppm(&self)->PackedFloat32Array {
        PackedFloat32Array::from(self.world.scalar_ppm().as_slice())
    }
    #[func]
    fn active_mask(&self)->PackedInt32Array {
        PackedInt32Array::from(self.world.active_mask().as_slice())
    }
    #[func]
    fn diffusion_plan(&self,dt:f32)->PackedFloat32Array {
        self.world.diffusion_plan(dt as f64).map_or_else(PackedFloat32Array::new,|(count,k,t)|
            PackedFloat32Array::from([count as f32,k as f32,t as f32].as_slice()))
    }
    #[func]
    fn apply_scalar_ppm(&mut self, ppm:PackedFloat32Array,dt:f32)->bool {
        self.world.apply_scalar_ppm(ppm.as_slice(),dt as f64)
    }

    #[func]
    fn reset(&mut self) {
        self.world.reset();
    }
    #[func]
    fn step(&mut self, dt: f32) {
        self.world.step(dt as f64);
    }
    #[func]
    fn fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.fields().as_slice())
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
    #[func]
    fn probe(&self, x: i32, y: i32, z: i32) -> PackedFloat32Array {
        if x < 0 || y < 0 || z < 0 {
            return PackedFloat32Array::new();
        }
        self.world
            .probe(x as usize, y as usize, z as usize)
            .map_or_else(PackedFloat32Array::new, |v| {
                PackedFloat32Array::from(v.as_slice())
            })
    }
}
struct ChemLibrary;
#[gdextension]
unsafe impl ExtensionLibrary for ChemLibrary {}
mod corrosion_bridge;

mod reaction_bridge;

mod crystal_bridge;

mod exchange_bridge;

mod material_bridge;

mod layer_bridge;

mod alkylation_bridge;

mod aldol_bridge;

mod optics_bridge;

mod grignard_bridge;

mod scalar_grid_bridge;
mod organic_bridge;

mod sandbox_bridge;
