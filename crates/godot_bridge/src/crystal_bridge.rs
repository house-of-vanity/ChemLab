use chemlab_sim::crystallization::CrystallizationModel;
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct CrystalWorld {
    base: Base<RefCounted>,
    world: CrystallizationModel,
}
#[godot_api]
impl IRefCounted for CrystalWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: CrystallizationModel::default(),
        }
    }
}
#[godot_api]
impl CrystalWorld {
    #[func]
    fn reset(&mut self) {
        self.world = CrystallizationModel::default();
    }
    #[func]
    fn add_salt(&mut self, grams: f64) -> f64 {
        self.world.add_salt_kg(grams / 1000.) * 1000.
    }
    #[func]
    fn add_water(&mut self, grams: f64) -> f64 {
        self.world.add_water_kg(grams / 1000.) * 1000.
    }
    #[func]
    fn set_temperature(&mut self, celsius: f64) -> bool {
        self.world.set_temperature(celsius)
    }
    #[func]
    fn advance(&mut self, seconds: f64) {
        self.world.advance(seconds);
    }
    #[func]
    fn gpu_state(&self)->PackedFloat32Array {
        PackedFloat32Array::from(self.world.gpu_state().as_slice())
    }
    #[func]
    fn accept_gpu_state(&mut self,state:PackedFloat32Array)->bool {
        self.world.accept_gpu_state(state.as_slice())
    }
    /// Stable site ID, physical crystal width/height/depth in meters, mass g.
    #[func]
    fn crystal_fields(&self) -> PackedFloat32Array {
        let population=self.world.population();
        let mut fields=Vec::with_capacity(population.count()*5);
        for (i,&mass) in population.masses().iter().enumerate() {
            if mass<=0. {continue;}
            let d=population.dimension_m(mass);
            fields.extend_from_slice(&[i as f32,d[0] as f32,d[1] as f32,d[2] as f32,(mass*1e3) as f32]);
        }
        PackedFloat32Array::from(fields.as_slice())
    }
    #[func]
    fn crystal_habit(&self)->i32 {self.world.population().material().habit as i32}
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
}
