//! Conservative reduced-order lab model. SI units, no Godot dependency.
pub mod atmosphere;
pub mod diffusion;
pub mod chemistry;
pub mod corrosion;
pub mod gas;
pub mod thermal;
pub mod sandbox_thermal;
pub mod surface_thermal;
pub mod solid_material;
pub mod shear;
pub mod thermochemistry;
pub mod gas_exchange;
pub mod crystallization;
pub mod materials;
pub mod substance_registry;
pub mod property_curve;
pub mod wall_materials;
pub mod wall_gameplay;
pub mod mixture;
pub mod optics;
pub mod layers;
pub mod layered_liquid;
pub const NX: usize = 24;
pub const NY: usize = 20;
pub const NZ: usize = 24;
pub const N: usize = NX * NY * NZ;
pub const DX: f32 = 0.005;
pub const VOLUME: f32 = DX * DX * DX;
pub const CAP_WATER: f32 = 1000.0 * VOLUME;
pub const CP_WATER: f32 = 4180.0;
pub const CP_VAPOR: f32 = 2010.0;
pub const LATENT_0: f32 = 2_500_000.0;
pub const BOIL: f32 = 100.0;
pub const LATENT_BOIL: f32 = LATENT_0 + (CP_VAPOR - CP_WATER) * BOIL;
pub const AIR_CAP: f32 = 1.2 * 1005.0 * VOLUME;
pub const MAX_TRANSPORT_DT: f32 = 0.025;
pub const VAPOR_DIFFUSIVITY: f32 = 2.5e-5; // m^2/s, water vapor in air near ambient conditions
pub const TUBE_SEGMENTS: usize = 24;
pub const TUBE_AREA_CELLS: f32 = std::f32::consts::PI * 2.5 * 2.5;
pub const TUBE_VOLUME: f32 = VOLUME * TUBE_AREA_CELLS;
pub const LIQUID_FALL_TIME: f32 = 0.03193; // sqrt(2*DX/9.81), seconds
const AMBIENT: f32 = 20.0;

/// Internal radius at each cell center, in cell units. The same profile is
/// exported through the graphics bridge, so the physical walls match rendering.
pub fn flask_profile() -> [f32; NY] {
    std::array::from_fn(|y| match y {
        0 => 8.0,
        1 => 9.5,
        2..=7 => 10.4,
        8..=15 => {
            let t = (y as f32 - 7.0) / 8.0;
            10.4 + (2.5 - 10.4) * t * t * (3.0 - 2.0 * t)
        }
        _ => 2.5,
    })
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Cell {
    pub water: f32,
    pub vapor: f32,
    pub energy: f32,
}
impl Cell {
    pub fn capacity(self) -> f32 {
        self.capacity_for(VOLUME)
    }
    fn capacity_for(self, volume: f32) -> f32 {
        AIR_CAP * volume / VOLUME + self.water * CP_WATER + self.vapor * CP_VAPOR
    }
    pub fn temp(self) -> f32 {
        self.temp_for(VOLUME)
    }
    fn temp_for(self, volume: f32) -> f32 {
        thermal::temperature_c(
            self.energy,
            self.vapor * LATENT_0,
            self.capacity_for(volume),
            0.,
        )
    }
    pub fn conductivity(self) -> f32 {
        0.026 + (0.60 - 0.026) * (self.water / CAP_WATER).clamp(0.0, 1.0)
    }
    fn at(water: f32, vapor: f32, temp: f32) -> Self {
        let mut c = Self {
            water,
            vapor,
            energy: 0.0,
        };
        c.energy = c.capacity() * temp + vapor * LATENT_0;
        c
    }
    fn gas_fraction(self) -> f32 {
        self.gas_fraction_for(VOLUME)
    }
    fn gas_fraction_for(self, volume: f32) -> f32 {
        (1. - self.water / (1000. * volume)).clamp(0.05, 1.)
    }
    fn sat_mass_for(self, volume: f32) -> f32 {
        let t = self.temp_for(volume).clamp(0., 100.);
        let p = 610.94 * (17.625 * t / (t + 243.04)).exp();
        p * volume * self.gas_fraction_for(volume) / (461.5 * (t + 273.15))
    }
}
/// Choose a representable transfer common to both f32 endpoints. The larger
/// final mass determines the ULP; quantization is below grid mass resolution.
fn common_mass_transfer(a: f32, b: f32, wanted: f32) -> f32 {
    let d = wanted.min(a).max(0.);
    // Below 1e-25 kg, a transfer is far below the cell inventory precision.
    // Keep the CPU and GPU contract identical and avoid subnormal ULPs.
    if d <= 1e-25 {
        return 0.;
    }
    let largest = a.max(b + d);
    let ulp = largest.next_up() - largest;
    if !ulp.is_finite() || ulp <= 0. {
        return 0.;
    }
    (((d as f64) / (ulp as f64)).floor() * (ulp as f64)) as f32
}
fn transfer_cell(a: &mut Cell, b: &mut Cell, wanted: f32, va: f32, vb: f32, vapor: bool) -> f32 {
    let dm = if vapor {
        common_mass_transfer(a.vapor, b.vapor, wanted)
    } else {
        common_mass_transfer(a.water, b.water, wanted.min((1000. * vb - b.water).max(0.)))
    };
    if dm <= 0. {
        return 0.;
    }
    let q = dm
        * if vapor {
            LATENT_0 + CP_VAPOR * a.temp_for(va)
        } else {
            CP_WATER * a.temp_for(va)
        };
    if vapor {
        a.vapor -= dm;
        b.vapor += dm
    } else {
        a.water -= dm;
        b.water += dm
    }
    a.energy -= q;
    b.energy += q;
    dm
}
pub fn ix(x: usize, y: usize, z: usize) -> usize {
    x + NX * (y + NY * z)
}
pub fn adjacent(x: usize, y: usize, z: usize) -> impl Iterator<Item = usize> {
    [
        if x > 0 { Some(ix(x - 1, y, z)) } else { None },
        if x + 1 < NX {
            Some(ix(x + 1, y, z))
        } else {
            None
        },
        if y > 0 { Some(ix(x, y - 1, z)) } else { None },
        if y + 1 < NY {
            Some(ix(x, y + 1, z))
        } else {
            None
        },
        if z > 0 { Some(ix(x, y, z - 1)) } else { None },
        if z + 1 < NZ {
            Some(ix(x, y, z + 1))
        } else {
            None
        },
    ]
    .into_iter()
    .flatten()
}

/// Immutable geometry cache. Each face connects adjacent active cells; no
/// transport, thermal exchange, or phase change can leak into solid space.
#[derive(Clone)]
struct Geometry {
    mask: Vec<bool>,
    active: Vec<usize>,
    walls: Vec<usize>,
    /// Bottom-to-top order: lower cell first, upper cell second.
    vertical: Vec<(usize, usize)>,
    horizontal_passes: [Vec<(usize, usize)>; 4],
    neighbors: Vec<[Option<usize>; 6]>,
    neck: Vec<usize>,
}
impl Geometry {
    fn new(mask: Vec<bool>, flask: bool) -> Self {
        let mut g = Self {
            mask,
            active: Vec::new(),
            walls: Vec::new(),
            vertical: Vec::new(),
            horizontal_passes: std::array::from_fn(|_| Vec::new()),
            neighbors: vec![[None; 6]; N],
            neck: Vec::new(),
        };
        for z in 0..NZ {
            for y in 0..NY {
                for x in 0..NX {
                    let i = ix(x, y, z);
                    if !g.mask[i] {
                        continue;
                    }
                    g.active.push(i);
                    let mut count = 0;
                    for j in adjacent(x, y, z) {
                        if g.mask[j] {
                            g.neighbors[i][count] = Some(j);
                            count += 1;
                        }
                    }
                    // Keep the original tank's bottom heater boundary behavior; for
                    // flasks cool every real exposed wall, including curved shoulders.
                    if (flask && count < 6)
                        || (!flask
                            && (y == NY - 1 || x == 0 || x == NX - 1 || z == 0 || z == NZ - 1))
                    {
                        g.walls.push(i);
                    }
                    if y + 1 < NY && g.mask[ix(x, y + 1, z)] {
                        g.vertical.push((i, ix(x, y + 1, z)));
                    }
                    for j in [
                        if x + 1 < NX {
                            Some(ix(x + 1, y, z))
                        } else {
                            None
                        },
                        if z + 1 < NZ {
                            Some(ix(x, y, z + 1))
                        } else {
                            None
                        },
                    ]
                    .into_iter()
                    .flatten()
                    {
                        if g.mask[j] {
                            let pass=if j==i+1 {x%2} else {2+z%2}; g.horizontal_passes[pass].push((i,j));
                        }
                    }
                    if flask && y == NY - 1 {
                        g.neck.push(i);
                    }
                }
            }
        }
        // Across different z columns the lower-to-upper requirement remains
        // true because each column has strictly increasing y.
        g
    }
}

#[derive(Clone)]
pub struct World {
    pub cells: Vec<Cell>,
    pub elapsed: f64,
    pub external_energy: f64,
    pub added_mass: f64,
    geometry: Geometry,
}
impl Default for World {
    fn default() -> Self {
        Self::new()
    }
}
impl World {
    fn with_geometry(geometry: Geometry) -> Self {
        let mut cells = vec![Cell::default(); N];
        for &i in &geometry.active {
            cells[i] = Cell::at(0., 0., AMBIENT);
        }
        Self {
            cells,
            elapsed: 0.,
            external_energy: 0.,
            added_mass: 0.,
            geometry,
        }
    }
    /// Original rectangular tank, preserved for reference tests.
    pub fn new() -> Self {
        let mut w = Self::with_geometry(Geometry::new(vec![true; N], false));
        for z in 2..NZ - 2 {
            for y in 0..4 {
                for x in 2..NX - 2 {
                    w.cells[ix(x, y, z)] = Cell::at(CAP_WATER * 0.91, 0., AMBIENT);
                }
            }
        }
        w
    }
    pub fn new_flask(fill: bool) -> Self {
        let radii = flask_profile();
        let mut mask = vec![false; N];
        let cx = (NX as f32 - 1.) / 2.;
        let cz = (NZ as f32 - 1.) / 2.;
        for z in 0..NZ {
            for y in 0..NY {
                for x in 0..NX {
                    let r2 = (x as f32 - cx).powi(2) + (z as f32 - cz).powi(2);
                    mask[ix(x, y, z)] = r2 <= radii[y] * radii[y];
                }
            }
        }
        let mut w = Self::with_geometry(Geometry::new(mask, true));
        if fill {
            for &i in &w.geometry.active {
                if (i / NX) % NY < 4 {
                    w.cells[i] = Cell::at(CAP_WATER * 0.91, 0., AMBIENT);
                }
            }
        }
        w
    }
    pub fn is_active(&self, i: usize) -> bool {
        self.geometry.mask.get(i).copied().unwrap_or(false)
    }
    pub fn active_count(&self) -> usize {
        self.geometry.active.len()
    }
    pub fn add_water(&mut self, x: usize, z: usize, grams: f32) {
        if !grams.is_finite() {
            return;
        }
        let x = x.min(NX - 1);
        let z = z.min(NZ - 1);
        let mut remaining = (grams.max(0.) / 1000.).min(0.05);
        for y in 0..NY {
            for zz in z.saturating_sub(2)..=(z + 2).min(NZ - 1) {
                for xx in x.saturating_sub(2)..=(x + 2).min(NX - 1) {
                    let i = ix(xx, y, zz);
                    if !self.geometry.mask[i] {
                        continue;
                    }
                    let c = &mut self.cells[i];
                    let dm = remaining.min((CAP_WATER - c.water).max(0.));
                    let before = c.water;
                    c.water += dm;
                    let dm = c.water - before;
                    c.energy += dm * CP_WATER * AMBIENT;
                    remaining -= dm;
                    self.added_mass += dm as f64;
                    self.external_energy += (dm * CP_WATER * AMBIENT) as f64;
                    if remaining <= 1e-9 {
                        return;
                    }
                }
            }
        }
    }
    pub fn prepare(&mut self, dt: f32, heater_w: f32, cooling: f32) {
        let dt = dt.clamp(0., 1.);
        self.elapsed += dt as f64;
        let mut wet = Vec::new();
        for z in 0..NZ {
            for x in 0..NX {
                for y in 0..2 {
                    let k = ix(x, y, z);
                    if self.geometry.mask[k] && self.cells[k].water > CAP_WATER * 0.01 {
                        wet.push(k)
                    }
                }
            }
        }
        if !wet.is_empty() {
            let q = dt * heater_w.clamp(0., 2500.) / wet.len() as f32;
            for k in wet {
                let c = &mut self.cells[k];
                let input = q.min((c.capacity() * 150. + c.vapor * LATENT_0 - c.energy).max(0.));
                c.energy += input;
                self.external_energy += input as f64;
            }
        }
        // Cold receiver wall is an idealized thermostat: bound exchange over dt.
        let coeff = (dt * (0.0005 + 2.5 * cooling.clamp(0., 1.))).min(0.8);
        for &i in &self.geometry.walls {
            let c = &mut self.cells[i];
            let q = (AMBIENT - c.temp()) * c.capacity() * coeff;
            c.energy += q;
            self.external_energy += q as f64;
        }
    }
    pub fn heat_cpu(&self, dt: f32) -> Vec<f32> {
        let mut out = vec![0.; N];
        let dt = dt.clamp(0., 1.);
        for &i in &self.geometry.active {
            let a = self.cells[i];
            let mut q = 0.;
            let ka = a.conductivity();
            let ca = a.capacity();
            let ta = a.temp();
            for j in self.geometry.neighbors[i].iter().flatten() {
                let b = self.cells[*j];
                let kb = b.conductivity();
                let conductance =
                    (dt * DX * 2. * ka * kb / (ka + kb)).min(0.12 * ca.min(b.capacity()));
                q += conductance * (b.temp() - ta);
            }
            out[i] = a.energy + q;
        }
        out
    }
    pub fn apply_heat(&mut self, values: &[f32]) -> bool {
        if values.len() != N
            || values
                .iter()
                .enumerate()
                .any(|(i, v)| !v.is_finite() || (!self.geometry.mask[i] && *v != 0.))
        {
            return false;
        }
        for &i in &self.geometry.active {
            self.cells[i].energy = values[i]
        }
        true
    }
    fn move_water(&mut self, a: usize, b: usize, dm: f32) {
        let (a, b) = two_mut(&mut self.cells, a, b);
        transfer_cell(a, b, dm, VOLUME, VOLUME, false);
    }
    fn move_vapor(&mut self, a: usize, b: usize, dm: f32) {
        let (a, b) = two_mut(&mut self.cells, a, b);
        transfer_cell(a, b, dm, VOLUME, VOLUME, true);
    }
    fn diffuse_vapor(&mut self, a: usize, b: usize, dt: f32) {
        // D*dt/dx^2 per face. Use concentrations in accessible gas volume;
        // smaller apertures reduce flux, and donor limiting preserves positivity.
        let fa = self.cells[a].gas_fraction();
        let fb = self.cells[b].gas_fraction();
        let dm = diffusion::explicit_fraction(VAPOR_DIFFUSIVITY as f64, dt as f64, DX as f64) as f32
            * fa.min(fb)
            * (self.cells[a].vapor / fa - self.cells[b].vapor / fb);
        if dm > 0. {
            self.move_vapor(a, b, dm)
        } else {
            self.move_vapor(b, a, -dm)
        }
    }
    fn phase(c: &mut Cell, dt: f32) {
        Self::phase_for(c, dt, VOLUME);
    }
    fn phase_for(c: &mut Cell, dt: f32, volume: f32) {
        let t = c.temp_for(volume);
        let cap_water = 1000. * volume;
        if t > BOIL && c.water > 0. {
            let excess = (c.energy - c.vapor * LATENT_0 - c.capacity_for(volume) * BOIL).max(0.);
            let dm = common_mass_transfer(c.water, c.vapor, excess / LATENT_BOIL);
            c.water -= dm;
            c.vapor += dm;
        } else if t < BOIL && c.vapor > 0. {
            let excess = (c.vapor - c.sat_mass_for(volume)).max(0.);
            let room = ((BOIL - t) * c.capacity_for(volume) / LATENT_BOIL).max(0.);
            let dm = common_mass_transfer(
                c.vapor,
                c.water,
                (excess * (8. * dt).min(1.))
                    .min(room)
                    .min((cap_water - c.water).max(0.)),
            );
            c.vapor -= dm;
            c.water += dm;
        }
        if c.water > 0. && c.water < cap_water * 0.95 && c.temp_for(volume) > 5. {
            let need = (c.sat_mass_for(volume) - c.vapor).max(0.);
            let dm = common_mass_transfer(
                c.water,
                c.vapor,
                (need * 0.08 * dt)
                    .min((c.temp_for(volume) * c.capacity_for(volume) / LATENT_0).max(0.)),
            );
            c.water -= dm;
            c.vapor += dm;
        }
    }
    fn transport_substep(&mut self, dt: f32) {
        for k in 0..self.geometry.active.len() {
            let i = self.geometry.active[k];
            Self::phase(&mut self.cells[i], dt);
        }
        // Gravity: approximate cell crossing from rest using sqrt(2*dx/g).
        // Bottom-to-top sweep prevents one parcel falling several cells in a substep.
        let fall = (dt / LIQUID_FALL_TIME).min(1.);
        for k in 0..self.geometry.vertical.len() {
            let (a, b) = self.geometry.vertical[k];
            self.move_water(b, a, self.cells[b].water * fall);
        }
        // Lateral liquid leveling on the same time scale, not a pressure solve.
        let leveling = (4.0 * dt).min(0.15);
        // Four disjoint face colors let the reference and device backend
        // advance each lateral pair with the identical dependency ordering.
        for pass in 0..4 {
            for k in 0..self.geometry.horizontal_passes[pass].len() {
                let (a,b)=self.geometry.horizontal_passes[pass][k];
                let dm=(self.cells[a].water-self.cells[b].water)*leveling;
                if dm>0. {self.move_water(a,b,dm);} else {self.move_water(b,a,-dm);}
                self.diffuse_vapor(a,b,dt);
            }
        }
        // Diffusion remains bidirectional in y, including downward from gas
        // trapped at the top. Buoyancy is a separate upward advection pass.
        for k in 0..self.geometry.vertical.len() {
            let (a, b) = self.geometry.vertical[k];
            self.diffuse_vapor(a, b, dt);
        }
        // Reverse sweep prevents newly lifted vapor cascading across many cells.
        for k in (0..self.geometry.vertical.len()).rev() {
            let (a, b) = self.geometry.vertical[k];
            let temperature_factor =
                ((self.cells[a].temp() - self.cells[b].temp()).max(0.) / 80.).min(1.);
            let speed = 0.035 + 0.12 * temperature_factor; // m/s reduced-order rising-plume estimate
            let fraction = (speed * dt / DX).min(0.85) * self.cells[b].gas_fraction();
            self.move_vapor(a, b, self.cells[a].vapor * fraction);
        }
    }
    pub fn finish(&mut self, dt: f32) {
        let dt = dt.clamp(0., 1.);
        if dt <= 0. {
            return;
        }
        let n = (dt / MAX_TRANSPORT_DT).ceil() as usize;
        let sub = dt / n as f32;
        for _ in 0..n {
            self.transport_substep(sub);
        }
    }
    pub fn step_cpu(&mut self, dt: f32, heater: f32, cool: f32) {
        self.prepare(dt, heater, cool);
        let e = self.heat_cpu(dt);
        assert!(self.apply_heat(&e));
        self.finish(dt);
    }
    /// RGBA: liquid kg, vapor kg, energy J, geometry mask (1 active, 0 solid).
    pub fn packed(&self) -> Vec<f32> {
        self.cells
            .iter()
            .enumerate()
            .flat_map(|(i, c)| {
                if self.geometry.mask[i] {
                    [c.water, c.vapor, c.energy, 1.]
                } else {
                    [0.; 4]
                }
            })
            .collect()
    }
    pub fn stats(&self) -> [f32; 7] {
        let mut w = 0.;
        let mut v = 0.;
        let mut e = 0.;
        let mut wt = 0.;
        let mut max_t = 20f32;
        for &i in &self.geometry.active {
            let c = self.cells[i];
            w += c.water;
            v += c.vapor;
            e += c.energy;
            wt += c.water * c.temp();
            max_t = max_t.max(c.temp());
        }
        [
            w * 1000.,
            v * 1000.,
            if w > 0. { wt / w } else { 20. },
            max_t,
            e,
            self.elapsed as f32,
            self.external_energy as f32,
        ]
    }
    pub fn surface(&self) -> Vec<f32> {
        let mut result = Vec::with_capacity(NX * NZ * 2);
        for z in 0..NZ {
            for x in 0..NX {
                let mut mass = 0.;
                let mut temp = 0.;
                let mut base = None;
                for y in 0..NY {
                    let i = ix(x, y, z);
                    if !self.geometry.mask[i] {
                        continue;
                    }
                    if base.is_none() {
                        base = Some(y)
                    }
                    let c = self.cells[i];
                    mass += c.water;
                    temp += c.water * c.temp();
                }
                result.push(if mass > 1e-9 {
                    mass / CAP_WATER + base.unwrap_or(0) as f32
                } else {
                    0.
                });
                result.push(if mass > 1e-9 { temp / mass } else { AMBIENT });
            }
        }
        result
    }
    pub fn vapor(&self) -> Vec<f32> {
        self.cells
            .iter()
            .enumerate()
            .map(|(i, c)| if self.geometry.mask[i] { c.vapor } else { 0. })
            .collect()
    }
}

/// Borrow two distinct cells, preserving the caller's order.
fn two_mut(c: &mut [Cell], a: usize, b: usize) -> (&mut Cell, &mut Cell) {
    if a < b {
        let (l, r) = c.split_at_mut(b);
        (&mut l[a], &mut r[0])
    } else {
        let (l, r) = c.split_at_mut(a);
        (&mut r[0], &mut l[b])
    }
}

/// One-dimensional finite-volume connector of 24 neighboring 5 mm segments.
/// A closed face blocks both heat and mass transport; all other segments remain
/// physical volumes. No direct endpoint-to-endpoint teleportation exists.
#[derive(Clone)]
pub struct Tube {
    pub segments: Vec<Cell>,
    faces_open: Vec<bool>,
    pub external_energy: f64,
}
impl Default for Tube {
    fn default() -> Self {
        Self::new()
    }
}
impl Tube {
    pub fn new() -> Self {
        Self {
            segments: vec![
                Cell {
                    water: 0.,
                    vapor: 0.,
                    energy: AIR_CAP * TUBE_AREA_CELLS * AMBIENT
                };
                TUBE_SEGMENTS
            ],
            faces_open: vec![true; TUBE_SEGMENTS + 1],
            external_energy: 0.,
        }
    }
    pub fn set_face_open(&mut self, face: usize, open: bool) -> bool {
        if let Some(f) = self.faces_open.get_mut(face) {
            *f = open;
            true
        } else {
            false
        }
    }
    pub fn face_open(&self, face: usize) -> bool {
        self.faces_open.get(face).copied().unwrap_or(false)
    }
    pub fn temp(&self, segment: usize) -> f32 {
        self.segments[segment].temp_for(TUBE_VOLUME)
    }
    pub fn vapor(&self) -> Vec<f32> {
        self.segments.iter().map(|c| c.vapor).collect()
    }
    pub fn water(&self) -> Vec<f32> {
        self.segments.iter().map(|c| c.water).collect()
    }
    pub fn stats(&self) -> [f32; 3] {
        let mut m = [0.; 3];
        for c in &self.segments {
            m[0] += c.water * 1000.;
            m[1] += c.vapor * 1000.;
            m[2] += c.energy;
        }
        m
    }
    fn prepare(&mut self, dt: f32, cooling: f32) {
        let coeff = (dt * (0.0005 + 2.5 * cooling.clamp(0., 1.))).min(0.8);
        for c in &mut self.segments {
            let q = (AMBIENT - c.temp_for(TUBE_VOLUME)) * c.capacity_for(TUBE_VOLUME) * coeff;
            c.energy += q;
            self.external_energy += q as f64;
        }
    }
}

/// Conservative transfer on one adjacent physical face. area is in cell-face
/// units, and advection direction models a reduced-order ventilating flow.
/// The flux depends on LOCAL concentrations; flow cannot jump over a face.
fn connector_face(
    a: &mut Cell,
    b: &mut Cell,
    va: f32,
    vb: f32,
    area: f32,
    dt: f32,
    drift: f32,
    liquid_drain: bool,
) -> f64 {
    let fa = a.gas_fraction_for(va);
    let fb = b.gas_fraction_for(vb);
    let ma = a.vapor / (va / VOLUME) / fa;
    let mb = b.vapor / (vb / VOLUME) / fb;
    let diff = diffusion::explicit_fraction(VAPOR_DIFFUSIVITY as f64, dt as f64, DX as f64) as f32 * area * fa.min(fb) * (ma - mb);
    let adv = drift * dt / DX * area * fa.min(fb) * if drift >= 0. { ma } else { mb };
    let dm = diff + adv;
    let net = if dm > 0. {
        transfer_cell(a, b, dm, va, vb, true)
    } else {
        -transfer_cell(b, a, -dm, vb, va, true)
    };
    // A gently sloped tube drains condensate into the receiving flask; source
    // endpoint does not suck liquid upward into the tube.
    if liquid_drain {
        let amount = a.water * (5. * dt).min(0.25) * area / (va / VOLUME);
        transfer_cell(a, b, amount, va, vb, false);
    }
    net as f64
}

/// Two flasks linked only by a physical, independently accounted tube.
#[derive(Clone)]
pub struct FlaskPair {
    pub source: World,
    pub receiver: World,
    pub tube: Tube,
    pub transfer_rate: f32,
    gpu_boundary_previous: [f64;3],
}
impl Default for FlaskPair {
    fn default() -> Self {
        Self::new()
    }
}
impl FlaskPair {
    pub fn new() -> Self {
        Self {
            source: World::new_flask(true),
            receiver: World::new_flask(false),
            tube: Tube::new(),
            transfer_rate: 0.,
            gpu_boundary_previous: [0.;3],
        }
    }
    /// Pack device-resident cells as two vec4s (liquid,vapor,energy,mask;
    /// cumulative boundary energy,scratch,spare,wall). Entire apparatus,
    /// including the actual tube volume, keeps the same geometry as CPU.
    pub fn gpu_snapshot(&mut self)->Vec<f32> {
        self.gpu_boundary_previous=[0.;3];
        let mut out=Vec::with_capacity((2*N+TUBE_SEGMENTS)*8);
        for world in [&self.source,&self.receiver] {
            for (i,c) in world.cells.iter().enumerate() {
                let active=world.geometry.mask[i];
                let wall=active && world.geometry.neighbors[i].iter().flatten().count()<6;
                out.extend_from_slice(&[c.water,c.vapor,c.energy,if active {1.}else{0.},
                    0.,0.,0.,if wall {1.}else{0.}]);
            }
        }
        for c in &self.tube.segments {
            out.extend_from_slice(&[c.water,c.vapor,c.energy,1.,0.,0.,0.,1.]);
        }
        out
    }
    pub fn gpu_face_mask(&self)->u32 {
        self.tube.faces_open.iter().enumerate().fold(0,|mask,(i,open)| if *open {mask|(1<<i)}else{mask})
    }
    /// Validate checkpoint transactionally. GPU metering is independently
    /// compared with the change in conserved total enthalpy, rather than
    /// treating the new total as its own boundary-energy ledger.
    pub fn apply_gpu_checkpoint(&mut self,values:&[f32],dt:f64,flow:f32)->bool {
        if values.len()!=(2*N+TUBE_SEGMENTS)*8 || !dt.is_finite() || !(0. ..=10.).contains(&dt)
            || !flow.is_finite() {eprintln!("distill GPU checkpoint shape/dt/flow: {} dt={} flow={}",values.len(),dt,flow);return false;}
        let mut next=Vec::with_capacity(2*N+TUBE_SEGMENTS);
        let mut boundary=[0.;3];
        let mut mass=[0.;2];let mut energy=[0.;2];
        for (i,p) in values.chunks_exact(8).enumerate() {
            let (old,active,wall,vol,kind)=if i<N {
                let w=&self.source;
                (w.cells[i],w.geometry.mask[i],w.geometry.mask[i]&&w.geometry.neighbors[i].iter().flatten().count()<6,VOLUME,0)
            } else if i<2*N {
                let j=i-N;let w=&self.receiver;
                (w.cells[j],w.geometry.mask[j],w.geometry.mask[j]&&w.geometry.neighbors[j].iter().flatten().count()<6,VOLUME,1)
            } else { (self.tube.segments[i-2*N],true,true,TUBE_VOLUME,2) };
            if p.iter().any(|q|!q.is_finite()) || p[3]!=(if active {1.}else{0.}) || p[7]!=(if wall {1.}else{0.})
                || (!active && p[..7].iter().any(|q|*q!=0.))
                || p[0]<0. || p[0]>1000.*vol+1e-10 || p[1]<0. {eprintln!("distill GPU invalid cell {} {:?}, active={} wall={} capacity={}",i,p,active,wall,1000.*vol);return false;}
            let c=Cell{water:p[0],vapor:p[1],energy:p[2]};
            if !c.temp_for(vol).is_finite(){eprintln!("distill GPU nonfinite temperature {} {:?}",i,c);return false;}
            mass[0]+=old.water as f64+old.vapor as f64; mass[1]+=c.water as f64+c.vapor as f64;
            energy[0]+=old.energy as f64; energy[1]+=c.energy as f64;boundary[kind]+=p[4] as f64;
            next.push(c);
        }
        let delta: [f64;3]=std::array::from_fn(|i|boundary[i]-self.gpu_boundary_previous[i]);
        let net=delta.iter().sum::<f64>();
        if (mass[1]-mass[0]).abs()>1e-6 || (energy[1]-energy[0]-net).abs()>0.05+2e-6*net.abs(){
            eprintln!("distill GPU checkpoint rejected: mass {} kg, energy {} J",mass[1]-mass[0],energy[1]-energy[0]-net);
            return false;
        }
        self.source.cells.copy_from_slice(&next[..N]);
        self.receiver.cells.copy_from_slice(&next[N..2*N]);
        self.tube.segments.copy_from_slice(&next[2*N..]);
        self.source.external_energy+=delta[0];self.receiver.external_energy+=delta[1];self.tube.external_energy+=delta[2];
        self.gpu_boundary_previous=boundary;
        self.source.elapsed+=dt;self.receiver.elapsed+=dt;self.transfer_rate=flow;
        true
    }
    pub fn prepare(&mut self, dt: f32, heater: f32, cooling: f32) {
        let dt = dt.clamp(0., 1.);
        self.source.prepare(dt, heater, 0.);
        self.receiver.prepare(dt, 0., cooling);
        self.tube.prepare(dt, cooling);
    }
    fn exchange(&mut self, dt: f32) -> f64 {
        for c in &mut self.tube.segments {
            World::phase_for(c, dt, TUBE_VOLUME);
        }
        // Reduced-order thermal circulation. Closed tube topology disables
        // through-flow; ordinary diffusion still acts on every open face.
        let delta = self.source.stats()[2] - self.receiver.stats()[2];
        let drift = if self.tube.faces_open.iter().all(|&o| o) {
            0.08 * (delta / 80.).clamp(-1., 1.)
        } else {
            0.
        };
        // Interior faces red/black: neighboring disjoint pairs. Matter can
        // advance at most two segments per substep, never cross the whole tube.
        for parity in 0..2 {
            for face in 1..TUBE_SEGMENTS {
                if face % 2 != parity || !self.tube.face_open(face) {
                    continue;
                }
                let (a, b) = two_mut(&mut self.tube.segments, face - 1, face);
                connector_face(
                    a,
                    b,
                    TUBE_VOLUME,
                    TUBE_VOLUME,
                    TUBE_AREA_CELLS,
                    dt,
                    drift,
                    true,
                );
            }
        }
        // End contacts are actual top-row cells within the flask mask.
        if self.tube.face_open(0) {
            for k in 0..self.source.geometry.neck.len() {
                let i = self.source.geometry.neck[k];
                connector_face(
                    &mut self.source.cells[i],
                    &mut self.tube.segments[0],
                    VOLUME,
                    TUBE_VOLUME,
                    1.,
                    dt,
                    drift,
                    false,
                );
            }
        }
        let mut net = 0.;
        let last = TUBE_SEGMENTS - 1;
        if self.tube.face_open(TUBE_SEGMENTS) {
            for k in 0..self.receiver.geometry.neck.len() {
                let i = self.receiver.geometry.neck[k];
                net += connector_face(
                    &mut self.tube.segments[last],
                    &mut self.receiver.cells[i],
                    TUBE_VOLUME,
                    VOLUME,
                    1.,
                    dt,
                    drift,
                    true,
                );
            }
        }
        net
    }
    pub fn finish(&mut self, dt: f32) {
        let dt = dt.clamp(0., 1.);
        if dt <= 0. {
            self.transfer_rate = 0.;
            return;
        }
        let n = (dt / MAX_TRANSPORT_DT).ceil() as usize;
        let sub = dt / n as f32;
        let mut net = 0.;
        for _ in 0..n {
            self.source.transport_substep(sub);
            self.receiver.transport_substep(sub);
            net += self.exchange(sub);
        }
        self.transfer_rate = (net * 1000. / dt as f64) as f32;
    }
    pub fn step_cpu(&mut self, dt: f32, heater: f32, cooling: f32) {
        self.prepare(dt, heater, cooling);
        let a = self.source.heat_cpu(dt);
        let b = self.receiver.heat_cpu(dt);
        assert!(self.source.apply_heat(&a));
        assert!(self.receiver.apply_heat(&b));
        self.finish(dt);
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    fn total(w: &World) -> (f64, f64) {
        (
            w.cells.iter().map(|c| (c.water + c.vapor) as f64).sum(),
            w.cells.iter().map(|c| c.energy as f64).sum(),
        )
    }
    #[test]
    fn heat_conserves() {
        let mut w = World::new();
        w.cells[0].energy += 1.;
        let (_, before) = total(&w);
        let e = w.heat_cpu(1.);
        w.apply_heat(&e);
        assert!((total(&w).1 - before).abs() < 0.01);
    }
    #[test]
    fn mass_and_energy_accounting() {
        let mut w = World::new();
        let (m, e) = total(&w);
        for _ in 0..120 {
            w.step_cpu(1., 1200., 0.2)
        }
        let (m2, e2) = total(&w);
        assert!((m - m2).abs() < 1e-5);
        assert!((e2 - e - w.external_energy).abs() < 40.);
        assert!(
            w.cells
                .iter()
                .all(|c| c.water >= 0. && c.vapor >= 0. && c.temp().is_finite())
        );
        assert!(w.stats()[1] > 0.);
    }
    #[test]
    fn phase_changes_without_losing_mass_or_energy() {
        let mut c = Cell::at(CAP_WATER * 0.8, 0., 120.);
        let e = c.energy;
        let m = c.water;
        World::phase(&mut c, 1.);
        assert!(c.vapor > 0.);
        assert!((c.temp() - 100.).abs() < 0.02);
        assert!((c.water + c.vapor - m).abs() < 1e-10);
        assert_eq!(c.energy, e);
    }
    #[test]
    fn condensation_releases_heat() {
        let mut c = Cell::at(0., CAP_WATER * 0.1, 20.);
        let e = c.energy;
        World::phase(&mut c, 1.);
        assert!(c.water > 0.);
        assert!(c.temp() > 20.);
        assert_eq!(c.energy, e);
    }
}

pub mod compartment;

pub mod sandbox;
pub mod phase_visual;
pub mod nearfield;
pub mod jet_foil;

pub mod stage_column;

pub mod mixture_vle;

pub mod thin_film;
