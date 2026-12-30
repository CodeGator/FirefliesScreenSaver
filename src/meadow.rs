//! The fireflies themselves. Each blinks to its own beat, gradually falls into step with its
//! neighbours, then the whole meadow scatters and starts over.

use std::f32::consts::TAU;

/// The most there can be; the picture has room for this many.
pub const MOST: usize = 180;
/// Numbers kept for each: x, height, nearness (0 far to 1 near), glow, colour, then the two
/// speeds (screen heights a second, across and up) and a spare.
pub const STRIDE: usize = 8;
pub const LEN: usize = MOST * STRIDE;
/// Seconds between the flashes of a burst.
const BURST_GAP: f32 = 0.3;
/// Seconds from one scattering to the next.
const ROUND: f32 = 330.0;
/// Seconds at the start of a round with everyone ignoring each other.
const ALONE: f32 = 45.0;
/// How far away a flash is noticed, in screen heights.
const SIGHT: f32 = 0.45;

/// Small xorshift generator; no need for a crate.
struct Rng(u64);

impl Rng {
    fn unit(&mut self) -> f32 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 >> 40) as f32 / (1u64 << 24) as f32
    }

    fn range(&mut self, lo: f32, hi: f32) -> f32 {
        lo + (hi - lo) * self.unit()
    }
}

struct Fly {
    x: f32,
    y: f32,
    near: f32,
    heading: f32,
    /// Position in the blink cycle, 0 to 1. It flashes on wrapping round.
    phase: f32,
    rate: f32,
    glow: f32,
    since: f32,
    /// Which of the colours the shader knows it glows: 0 yellow green, 1 warm yellow.
    hue: f32,
    /// How many flashes make up each blink.
    burst: u32,
    /// Flashes of the current blink still to come.
    pending: u32,
    /// Seconds until the next of them.
    next: f32,
    /// How fast it is flying, across and up, in screen heights a second.
    velocity: [f32; 2],
}

pub struct Meadow {
    /// The screen's width in screen heights.
    aspect: f32,
    time: f32,
    rng: Rng,
    flies: Vec<Fly>,
    /// How strongly a neighbour's flash hurries a firefly; 0 keeps them all to themselves.
    pull: f32,
    /// What their flying speed is multiplied by.
    speed: f32,
    /// What the shader reads.
    pub data: [f32; LEN],
}

impl Meadow {
    pub fn new(aspect: f32, seed: u64, count: usize, pull: f32, speed: f32) -> Self {
        let mut rng = Rng(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1);
        let flies = (0..count.min(MOST))
            .map(|_| {
                let near = rng.unit().powf(1.6);
                // Most are yellow green, and some a warmer, paler yellow.
                let hue = if rng.unit() < 0.75 { 0.0 } else { 1.0 };
                // Some blink twice or three times in quick succession, as some species do.
                let burst = match rng.unit() {
                    v if v < 0.7 => 1,
                    v if v < 0.9 => 2,
                    _ => 3,
                };
                Fly {
                    x: rng.range(0.0, aspect),
                    // Nearer ones range lower and higher; far ones hug the horizon.
                    y: 0.30 + rng.range(-0.22, 0.22) * (0.35 + near),
                    near,
                    heading: rng.range(0.0, TAU),
                    phase: 0.0,
                    rate: 0.0,
                    glow: 0.0,
                    since: 10.0,
                    hue,
                    burst,
                    pending: 0,
                    next: 0.0,
                    velocity: [0.0; 2],
                }
            })
            .collect();
        let mut meadow = Self {
            aspect,
            time: 0.0,
            rng,
            flies,
            pull,
            speed,
            data: [0.0; LEN],
        };
        meadow.scatter();
        meadow.pack();
        meadow
    }

    pub fn count(&self) -> usize {
        self.flies.len()
    }

    fn scatter(&mut self) {
        for f in &mut self.flies {
            f.phase = self.rng.unit();
            f.rate = self.rng.range(0.985, 1.015) / 2.6;
        }
    }

    fn pack(&mut self) {
        let slots = self.data.as_chunks_mut::<STRIDE>().0.iter_mut();
        for (slot, f) in slots.zip(&self.flies) {
            *slot = [
                f.x,
                f.y,
                f.near,
                f.glow,
                f.hue,
                f.velocity[0],
                f.velocity[1],
                0.0,
            ];
        }
    }

    pub fn step(&mut self, dt: f32) {
        let before = self.time % ROUND;
        self.time += dt;
        let now = self.time % ROUND;
        if now < before {
            self.scatter();
        }

        let mut flashed = Vec::new();
        for f in &mut self.flies {
            f.heading += self.rng.range(-1.0, 1.0) * dt * 3.0;
            let speed = (0.008 + 0.022 * f.near) * self.speed;
            f.velocity = [f.heading.cos() * speed, f.heading.sin() * speed * 0.6];
            f.x = (f.x + f.velocity[0] * dt).rem_euclid(self.aspect);
            f.y += f.velocity[1] * dt;
            let (low, high) = (0.14 - 0.06 * f.near, 0.36 + 0.24 * f.near);
            if (f.y < low && f.heading.sin() < 0.0) || (f.y > high && f.heading.sin() > 0.0) {
                f.heading = -f.heading;
            }

            f.since += dt;
            // The rest of a burst follows the first flash, without hurrying anyone else.
            if f.pending > 0 {
                f.next -= dt;
                if f.next <= 0.0 {
                    f.pending -= 1;
                    f.next = BURST_GAP;
                    f.since = 0.0;
                }
            }
            // A quick rise and a slower dying away.
            f.glow = (f.since / 0.08).min(1.0) * (-(f.since - 0.08).max(0.0) / 0.32).exp();
            f.phase += f.rate * dt;
            if f.phase >= 1.0 {
                f.phase -= 1.0;
                f.since = 0.0;
                f.pending = f.burst - 1;
                f.next = BURST_GAP;
                flashed.push((f.x, f.y));
            }
        }

        // Seeing a neighbour flash hurries a firefly that is nearly due.
        if now > ALONE && self.pull > 0.0 {
            for (x, y) in flashed {
                for f in &mut self.flies {
                    let dx = (f.x - x).abs();
                    let dx = dx.min(self.aspect - dx);
                    if f.since > 0.5 && dx * dx + (f.y - y) * (f.y - y) < SIGHT * SIGHT {
                        f.phase = (f.phase + self.pull * f.phase).min(1.0);
                    }
                }
            }
        }
        self.pack();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scene::STEP;

    /// How closely the blinks agree: 0 is scattered, 1 is in unison.
    fn agreement(meadow: &Meadow) -> f32 {
        let (s, c) = meadow.flies.iter().fold((0.0, 0.0), |(s, c), f| {
            let (fs, fc) = (f.phase * TAU).sin_cos();
            (s + fs, c + fc)
        });
        (s * s + c * c).sqrt() / meadow.count() as f32
    }

    /// The agreement shortly before the meadow scatters.
    fn agreement_late(seed: u64, pull: f32) -> f32 {
        let mut meadow = Meadow::new(2.39, seed, 110, pull, 1.0);
        for _ in 0..(ROUND as u32 - 30) * 60 {
            meadow.step(STEP);
        }
        agreement(&meadow)
    }

    #[test]
    fn falls_into_step_only_if_asked() {
        for seed in [1, 7, 12345] {
            let together = agreement_late(seed, 0.0028);
            assert!(together > 0.8, "never synchronises: {together}");
            let apart = agreement_late(seed, 0.0);
            assert!(apart < 0.4, "synchronised unasked: {apart}");
        }
    }
}
