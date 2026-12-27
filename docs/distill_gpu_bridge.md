# Distill GPU bridge integration
The following methods are now integrated in crates/godot_bridge/src/lib.rs in existing
#[godot_api] impl ChemWorld (e.g. immediately before flask_profile).
```rust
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
```
To reproduce the validated test, build/copy DLL and run Godot Forward+ res://main.tscn -- --distill-full-gpu-smoke
Startup performs an independent 16-tick parity check and CPU fallback if it
fails. Runtime state stays on GPU between checkpoints and entire CPU
reference replays pending ticks only on a rejected checkpoint.

Integrated RTX test passed the heated 50 s CPU/GPU comparison with closed/reopened tube, including total mass and enthalpy checkpoint validation. See [compute benchmarks](compute.md).
