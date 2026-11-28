/// A single espresso (or brew) attempt and everything that produced it.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct Shot {
    /// Grinder setting, as the grinder displays it (works for stepless dials too).
    pub grind_setting: f64,
    /// Dry coffee in, grams.
    pub dose_g: f64,
    /// Beverage out, grams.
    pub yield_g: f64,
    /// Total brew time, seconds.
    pub brew_time_s: f64,
    /// Brew water temperature, °C (not every machine exposes it).
    pub temp_c: Option<f64>,
}

impl Shot {
    /// Brew ratio (yield / dose), e.g. 2.0 for a classic 1:2 espresso.
    pub fn ratio(&self) -> f64 {
        if self.dose_g <= 0.0 {
            return 0.0;
        }
        self.yield_g / self.dose_g
    }
}

/// Brew ratio (yield / dose) for a shot. Exported for the UI layers;
/// Rust callers can use `Shot::ratio` directly.
#[uniffi::export]
pub fn shot_ratio(shot: &Shot) -> f64 {
    shot.ratio()
}

/// What the brew should hit. Defaults model a classic espresso;
/// the user can tune these per bean or per style (lungo, ristretto, filter…).
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct Targets {
    /// Target brew ratio (yield / dose).
    pub ratio: f64,
    /// Acceptable brew-time window, seconds.
    pub time_low_s: f64,
    pub time_high_s: f64,
}

#[uniffi::export]
pub fn espresso_targets() -> Targets {
    targets_for(BrewStyle::Espresso)
}

/// How the shot is meant to be pulled. Sets the default targets.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum BrewStyle {
    /// Short and intense, ~1:1.5.
    Ristretto,
    /// The classic, ~1:2.
    Espresso,
    /// Long and lighter-bodied, ~1:3.
    Lungo,
}

/// Standard targets for a brew style; starting points the user can tune later.
#[uniffi::export]
pub fn targets_for(style: BrewStyle) -> Targets {
    match style {
        BrewStyle::Ristretto => Targets {
            ratio: 1.5,
            time_low_s: 25.0,
            time_high_s: 32.0,
        },
        BrewStyle::Espresso => Targets {
            ratio: 2.0,
            time_low_s: 25.0,
            time_high_s: 32.0,
        },
        BrewStyle::Lungo => Targets {
            ratio: 3.0,
            time_low_s: 30.0,
            time_high_s: 40.0,
        },
    }
}

/// How the shot tasted. The single most important dial-in input.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Taste {
    /// Sour, sharp, salty, quick-finishing: under-extracted.
    Sour,
    Balanced,
    /// Bitter, harsh, drying, hollow: over-extracted.
    Bitter,
}
