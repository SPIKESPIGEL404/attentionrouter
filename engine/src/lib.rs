//! Offline, one-session replay. A delegation requests a review, not an intervention.
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, num::NonZeroU64};

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Observation {
    pub t_ms: u64,
    pub signals: BTreeMap<String, bool>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Program {
    pub signal: String,
    pub for_ms: NonZeroU64,
}

#[derive(Debug, PartialEq, Serialize)]
#[serde(rename_all = "UPPERCASE")]
pub enum Decision {
    Wait,
    Delegate,
}

pub enum Strategy {
    Fixed,
    Sustained(Program),
}

pub struct Router {
    strategy: Strategy,
    previous_ms: Option<u64>,
    active_since: Option<u64>,
    delegated: bool,
}

impl Router {
    pub fn new(strategy: Strategy) -> Self {
        Self {
            strategy,
            previous_ms: None,
            active_since: None,
            delegated: false,
        }
    }

    pub fn update(&mut self, observation: &Observation) -> Result<Decision, &'static str> {
        let now = observation.t_ms;
        if self.previous_ms.is_some_and(|t| now <= t) {
            return Err("timestamps must strictly increase");
        }
        let previous = self.previous_ms.replace(now);
        let delegate = match &self.strategy {
            // Session time starts at zero. Skip missed ticks instead of queuing them.
            Strategy::Fixed => now / 10_000 > previous.unwrap_or(0) / 10_000,
            Strategy::Sustained(program) => {
                // The synthetic stream is sampled at 1 Hz. Do not bridge a missing sample.
                if previous.is_some_and(|t| now - t > 1_500) {
                    self.active_since = None;
                }
                if observation.signals.get(&program.signal) != Some(&true) {
                    self.active_since = None;
                    return Ok(Decision::Wait);
                }
                if self.active_since.is_none() {
                    self.delegated = false;
                }
                let start = self.active_since.get_or_insert(now);
                let due = !self.delegated && now - *start >= program.for_ms.get();
                self.delegated |= due;
                due
            }
        };
        Ok(if delegate {
            Decision::Delegate
        } else {
            Decision::Wait
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use Decision::{Delegate, Wait};

    fn sample(t_ms: u64, feed: Option<bool>) -> Observation {
        Observation {
            t_ms,
            signals: feed.into_iter().map(|v| ("feed".into(), v)).collect(),
        }
    }

    #[test]
    fn sustained_evidence_requires_continuity_and_rearms_after_an_exit() {
        let mut router = Router::new(Strategy::Sustained(Program {
            signal: "feed".into(),
            for_ms: NonZeroU64::new(2_000).unwrap(),
        }));
        for t in [0, 1_000, 4_000, 5_000] {
            assert_eq!(router.update(&sample(t, Some(true))), Ok(Wait));
        }
        assert_eq!(router.update(&sample(6_000, None)), Ok(Wait));
        for t in [7_000, 7_800, 8_999] {
            assert_eq!(router.update(&sample(t, Some(true))), Ok(Wait));
        }
        assert_eq!(router.update(&sample(9_000, Some(true))), Ok(Delegate));
        assert_eq!(router.update(&sample(10_000, Some(true))), Ok(Wait));
        assert_eq!(router.update(&sample(11_000, Some(false))), Ok(Wait));
        for t in [12_000, 13_000] {
            assert_eq!(router.update(&sample(t, Some(true))), Ok(Wait));
        }
        assert_eq!(router.update(&sample(14_000, Some(true))), Ok(Delegate));
    }

    #[test]
    fn fixed_skips_backlog_and_rejects_time_travel() {
        let mut router = Router::new(Strategy::Fixed);
        assert_eq!(router.update(&sample(9_999, None)), Ok(Wait));
        assert_eq!(router.update(&sample(10_000, None)), Ok(Delegate));
        assert!(router.update(&sample(9_000, None)).is_err());
        assert_eq!(router.update(&sample(35_000, None)), Ok(Delegate));
        assert_eq!(router.update(&sample(36_000, None)), Ok(Wait));
    }
}
