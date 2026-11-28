//! The dial-in engine: given a shot and how it tasted, say what to change next.
//!
//! The ordering encodes standard dial-in practice: fix the ratio first (it
//! defines the shot), then grind (the coarsest lever for extraction), then
//! temperature (fine trim once grind is close). One main change per shot.

use crate::models::{Shot, Targets, Taste};

#[cfg(test)]
use crate::models::{targets_for, BrewStyle};

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Parameter {
    GrindSize,
    YieldAmount,
    Temperature,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Direction {
    /// For GrindSize this means coarser; for Temperature, hotter.
    Increase,
    /// For GrindSize this means finer; for Temperature, cooler.
    Decrease,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Magnitude {
    Small,
    Medium,
    Large,
}

/// One suggested change, with the reasoning spelled out for the UI.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct Adjustment {
    pub parameter: Parameter,
    pub direction: Direction,
    pub magnitude: Magnitude,
    pub reason: String,
}

#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct Advice {
    /// Highest-priority first. Make the first change, pull another shot.
    pub adjustments: Vec<Adjustment>,
    /// One-line human summary for the UI.
    pub summary: String,
    /// True when taste and timing both landed: stop fiddling, enjoy.
    pub dialed_in: bool,
}

/// Core entry point: what should change before the next shot?
#[uniffi::export]
pub fn advise(shot: &Shot, taste: Taste, targets: &Targets) -> Advice {
    let mut adjustments = Vec::new();

    let ratio = shot.ratio();
    let ratio_err = ratio - targets.ratio;
    let fast = shot.brew_time_s < targets.time_low_s;
    let slow = shot.brew_time_s > targets.time_high_s;

    // 1. Ratio: if yield is well off target, nothing else is comparable
    //    between shots. Fix it first.
    if ratio_err.abs() > 0.3 && shot.dose_g > 0.0 {
        let (direction, verb) = if ratio_err > 0.0 {
            (Direction::Decrease, "shorter")
        } else {
            (Direction::Increase, "longer")
        };
        adjustments.push(Adjustment {
            parameter: Parameter::YieldAmount,
            direction,
            magnitude: Magnitude::Medium,
            reason: format!(
                "Ratio was 1:{ratio:.1} vs the 1:{:.1} target — stop the shot {verb} \
                 (around {:.0} g out for this dose).",
                targets.ratio,
                shot.dose_g * targets.ratio,
            ),
        });
    }

    // 2. Grind: the main extraction lever. Taste leads; timing sets how far off
    //    we are. Timing alone (balanced taste) gets a gentler nudge.
    match taste {
        Taste::Sour => {
            adjustments.push(Adjustment {
                parameter: Parameter::GrindSize,
                direction: Direction::Decrease,
                magnitude: if fast { Magnitude::Large } else { Magnitude::Medium },
                reason: if fast {
                    format!(
                        "Sour and fast ({:.0} s): clearly under-extracted — grind \
                         noticeably finer.",
                        shot.brew_time_s
                    )
                } else {
                    "Sour: under-extracted — grind finer.".to_string()
                },
            });
            // Temperature only as a secondary trim when timing is already fine.
            if !fast && !slow {
                adjustments.push(Adjustment {
                    parameter: Parameter::Temperature,
                    direction: Direction::Increase,
                    magnitude: Magnitude::Small,
                    reason: "Timing is already in range: if finer doesn't fix the \
                             sourness, raise brew temperature 1–2 °C."
                        .to_string(),
                });
            }
        }
        Taste::Bitter => {
            adjustments.push(Adjustment {
                parameter: Parameter::GrindSize,
                direction: Direction::Increase,
                magnitude: if slow { Magnitude::Large } else { Magnitude::Medium },
                reason: if slow {
                    format!(
                        "Bitter and slow ({:.0} s): clearly over-extracted — grind \
                         noticeably coarser.",
                        shot.brew_time_s
                    )
                } else {
                    "Bitter: over-extracted — grind coarser.".to_string()
                },
            });
            if !fast && !slow {
                adjustments.push(Adjustment {
                    parameter: Parameter::Temperature,
                    direction: Direction::Decrease,
                    magnitude: Magnitude::Small,
                    reason: "Timing is already in range: if coarser doesn't fix the \
                             bitterness, drop brew temperature 1–2 °C."
                        .to_string(),
                });
            }
        }
        Taste::Balanced => {
            if fast {
                adjustments.push(Adjustment {
                    parameter: Parameter::GrindSize,
                    direction: Direction::Decrease,
                    magnitude: Magnitude::Small,
                    reason: format!(
                        "Tastes good but ran fast ({:.0} s vs {:.0}–{:.0} s): a touch \
                         finer should add body without losing balance.",
                        shot.brew_time_s, targets.time_low_s, targets.time_high_s
                    ),
                });
            } else if slow {
                adjustments.push(Adjustment {
                    parameter: Parameter::GrindSize,
                    direction: Direction::Increase,
                    magnitude: Magnitude::Small,
                    reason: format!(
                        "Tastes good but ran slow ({:.0} s vs {:.0}–{:.0} s): a touch \
                         coarser protects against bitterness creeping in.",
                        shot.brew_time_s, targets.time_low_s, targets.time_high_s
                    ),
                });
            }
        }
    }

    let dialed_in = adjustments.is_empty();
    let summary = if dialed_in {
        "Dialed in — balanced taste, timing and ratio on target. Lock it in.".to_string()
    } else {
        // The first adjustment is the one to act on.
        adjustments[0].reason.clone()
    };

    Advice {
        adjustments,
        summary,
        dialed_in,
    }
}

/// Turn a grind adjustment into a concrete setting to try next.
///
/// `step` is the smallest meaningful move on this grinder's dial (e.g. 1.0 on
/// a stepped grinder, 0.5 or less on stepless marked in numbers). Assumes the
/// common convention that higher numbers are coarser. Returns `None` for
/// non-grind adjustments.
#[uniffi::export]
pub fn suggested_grind(current: f64, adjustment: &Adjustment, step: f64) -> Option<f64> {
    if adjustment.parameter != Parameter::GrindSize {
        return None;
    }
    let steps = match adjustment.magnitude {
        Magnitude::Small => 1.0,
        Magnitude::Medium => 2.0,
        Magnitude::Large => 3.0,
    };
    let delta = step.abs() * steps;
    Some(match adjustment.direction {
        Direction::Increase => current + delta,
        Direction::Decrease => current - delta,
    })
}

/// A shot plus how it tasted — the unit of dial-in history.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct TastedShot {
    pub shot: Shot,
    pub taste: Taste,
}

/// Where to set the grinder when returning to a bean, given its shot history
/// (newest first). Prefers the most recent dialed-in shot's setting; failing
/// that, applies the engine's grind advice to the most recent shot. `None`
/// with no history.
#[uniffi::export]
pub fn suggest_starting_grind(
    history: Vec<TastedShot>,
    targets: &Targets,
    step: f64,
) -> Option<f64> {
    for entry in &history {
        if advise(&entry.shot, entry.taste, targets).dialed_in {
            return Some(entry.shot.grind_setting);
        }
    }
    let latest = history.first()?;
    let advice = advise(&latest.shot, latest.taste, targets);
    advice
        .adjustments
        .iter()
        .find_map(|a| suggested_grind(latest.shot.grind_setting, a, step))
        .or(Some(latest.shot.grind_setting))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::espresso_targets;

    fn shot(grind: f64, dose: f64, yield_g: f64, time: f64) -> Shot {
        Shot {
            grind_setting: grind,
            dose_g: dose,
            yield_g,
            brew_time_s: time,
            temp_c: Some(93.0),
        }
    }

    #[test]
    fn sour_and_fast_means_much_finer() {
        let advice = advise(&shot(14.0, 18.0, 36.0, 19.0), Taste::Sour, &espresso_targets());
        let first = &advice.adjustments[0];
        assert_eq!(first.parameter, Parameter::GrindSize);
        assert_eq!(first.direction, Direction::Decrease);
        assert_eq!(first.magnitude, Magnitude::Large);
        assert!(!advice.dialed_in);
    }

    #[test]
    fn bitter_and_slow_means_much_coarser() {
        let advice = advise(&shot(10.0, 18.0, 36.0, 40.0), Taste::Bitter, &espresso_targets());
        let first = &advice.adjustments[0];
        assert_eq!(first.parameter, Parameter::GrindSize);
        assert_eq!(first.direction, Direction::Increase);
        assert_eq!(first.magnitude, Magnitude::Large);
    }

    #[test]
    fn sour_with_good_timing_suggests_temp_as_backup() {
        let advice = advise(&shot(12.0, 18.0, 36.0, 28.0), Taste::Sour, &espresso_targets());
        assert_eq!(advice.adjustments[0].parameter, Parameter::GrindSize);
        assert_eq!(advice.adjustments[1].parameter, Parameter::Temperature);
        assert_eq!(advice.adjustments[1].direction, Direction::Increase);
    }

    #[test]
    fn ratio_way_off_is_fixed_first() {
        // 18 g in, 54 g out = 1:3 — way past the 1:2 target.
        let advice = advise(&shot(12.0, 18.0, 54.0, 28.0), Taste::Sour, &espresso_targets());
        let first = &advice.adjustments[0];
        assert_eq!(first.parameter, Parameter::YieldAmount);
        assert_eq!(first.direction, Direction::Decrease);
    }

    #[test]
    fn balanced_and_in_range_is_dialed_in() {
        let advice = advise(
            &shot(12.0, 18.0, 36.0, 28.0),
            Taste::Balanced,
            &espresso_targets(),
        );
        assert!(advice.dialed_in);
        assert!(advice.adjustments.is_empty());
    }

    #[test]
    fn balanced_but_fast_gets_small_nudge() {
        let advice = advise(
            &shot(12.0, 18.0, 36.0, 20.0),
            Taste::Balanced,
            &espresso_targets(),
        );
        assert_eq!(advice.adjustments.len(), 1);
        assert_eq!(advice.adjustments[0].magnitude, Magnitude::Small);
        assert_eq!(advice.adjustments[0].direction, Direction::Decrease);
    }

    #[test]
    fn suggested_grind_moves_finer_by_magnitude() {
        let advice = advise(&shot(14.0, 18.0, 36.0, 19.0), Taste::Sour, &espresso_targets());
        // Sour + fast → Large finer move: 3 steps of 0.5 below 14.0.
        let next = suggested_grind(14.0, &advice.adjustments[0], 0.5);
        assert_eq!(next, Some(12.5));
    }

    #[test]
    fn suggested_grind_is_none_for_non_grind_adjustments() {
        let advice = advise(&shot(12.0, 18.0, 54.0, 28.0), Taste::Sour, &espresso_targets());
        // First adjustment is the yield fix.
        assert_eq!(suggested_grind(12.0, &advice.adjustments[0], 0.5), None);
    }

    #[test]
    fn style_targets_judge_the_same_shot_differently() {
        // 18 g → 36 g in 28 s: dialed in as espresso, way over as ristretto.
        let s = shot(12.0, 18.0, 36.0, 28.0);
        assert!(advise(&s, Taste::Balanced, &targets_for(BrewStyle::Espresso)).dialed_in);
        let ristretto = advise(&s, Taste::Balanced, &targets_for(BrewStyle::Ristretto));
        assert_eq!(ristretto.adjustments[0].parameter, Parameter::YieldAmount);
        assert_eq!(ristretto.adjustments[0].direction, Direction::Decrease);
    }

    #[test]
    fn starting_grind_prefers_most_recent_dialed_in_shot() {
        let history = vec![
            // Newest: sour experiment at 11.0.
            TastedShot { shot: shot(11.0, 18.0, 36.0, 26.0), taste: Taste::Sour },
            // Earlier: dialed in at 12.5.
            TastedShot { shot: shot(12.5, 18.0, 36.0, 28.0), taste: Taste::Balanced },
        ];
        assert_eq!(
            suggest_starting_grind(history, &espresso_targets(), 0.5),
            Some(12.5)
        );
    }

    #[test]
    fn starting_grind_applies_advice_when_never_dialed_in() {
        // Only shot was sour + fast at 14.0 → suggest the large finer move.
        let history = vec![TastedShot {
            shot: shot(14.0, 18.0, 36.0, 19.0),
            taste: Taste::Sour,
        }];
        assert_eq!(
            suggest_starting_grind(history, &espresso_targets(), 0.5),
            Some(12.5)
        );
    }

    #[test]
    fn starting_grind_none_without_history() {
        assert_eq!(suggest_starting_grind(vec![], &espresso_targets(), 0.5), None);
    }

    #[test]
    fn zero_dose_does_not_panic_or_advise_yield() {
        let advice = advise(&shot(12.0, 0.0, 36.0, 28.0), Taste::Balanced, &espresso_targets());
        assert!(advice
            .adjustments
            .iter()
            .all(|a| a.parameter != Parameter::YieldAmount));
    }
}
