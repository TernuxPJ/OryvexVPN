//! Patched `saturating-time` 0.4.0 for OryvexCore.
//!
//! Upstream `saturating-time 0.4.0`'s `find_limit` only halves its step when
//! `checked_add` / `checked_sub` returns `None`. On Windows, `SystemTime` is
//! backed by `FILETIME` (100 ns ticks), so a step smaller than 100 ns (e.g. 1 ns)
//! truncates to 0 and returns `Some(current)` without advancing — causing an
//! infinite loop during Arti's first consensus parse (~15% bootstrap).
//!
//! This patched implementation requires `next != current` to accept a step;
//! otherwise it halves `step` and terminates cleanly in O(log(Duration::MAX))
//! iterations on every platform (Windows, Linux, macOS, Android, BSD).

#![forbid(unsafe_code)]

use std::sync::OnceLock;
use std::time::{Duration, Instant, SystemTime};

mod internal {
    pub trait SaturatingTime {}
    impl SaturatingTime for std::time::Instant {}
    impl SaturatingTime for std::time::SystemTime {}
}

/// Trait for limits and saturating arithmetic on `std::time` types.
pub trait SaturatingTime: internal::SaturatingTime + Copy + Ord + Sized {
    /// Returns the maximum representable value for this type.
    fn max_value() -> Self;

    /// Returns the minimum representable value for this type.
    fn min_value() -> Self;

    /// Saturating addition. Computes `self + duration`, saturating at [`Self::max_value()`].
    fn saturating_add(self, duration: Duration) -> Self;

    /// Saturating subtraction. Computes `self - duration`, saturating at [`Self::min_value()`].
    fn saturating_sub(self, duration: Duration) -> Self;

    /// Saturating duration since `earlier`, returning `Duration::ZERO` if `earlier >= self`.
    fn saturating_duration_since(self, earlier: Self) -> Duration;
}

/// Binary-searches toward the representable extreme of `T` without ever looping
/// indefinitely on coarse-granularity clocks such as Windows `FILETIME` (100 ns).
fn find_limit<T>(start: T, op: impl Fn(&T, Duration) -> Option<T>) -> T
where
    T: Copy + Eq,
{
    let mut current = start;
    let mut step = Duration::MAX;

    // 512 iterations is far beyond the ~96 halvings of Duration::MAX and guarantees
    // finite termination on every Windows/POSIX/embedded clock representation.
    for _ in 0..512 {
        match op(&current, step) {
            Some(next) if next != current => {
                current = next;
            }
            _ => {
                if step.is_zero() {
                    return current;
                }
                step /= 2;
            }
        }
    }
    current
}

impl SaturatingTime for SystemTime {
    fn max_value() -> Self {
        static MAX: OnceLock<SystemTime> = OnceLock::new();
        *MAX.get_or_init(|| find_limit(SystemTime::UNIX_EPOCH, SystemTime::checked_add))
    }

    fn min_value() -> Self {
        static MIN: OnceLock<SystemTime> = OnceLock::new();
        *MIN.get_or_init(|| find_limit(SystemTime::UNIX_EPOCH, SystemTime::checked_sub))
    }

    fn saturating_add(self, duration: Duration) -> Self {
        self.checked_add(duration).unwrap_or_else(Self::max_value)
    }

    fn saturating_sub(self, duration: Duration) -> Self {
        self.checked_sub(duration).unwrap_or_else(Self::min_value)
    }

    fn saturating_duration_since(self, earlier: Self) -> Duration {
        self.duration_since(earlier).unwrap_or(Duration::ZERO)
    }
}

impl SaturatingTime for Instant {
    fn max_value() -> Self {
        static MAX: OnceLock<Instant> = OnceLock::new();
        *MAX.get_or_init(|| find_limit(Instant::now(), Instant::checked_add))
    }

    fn min_value() -> Self {
        static MIN: OnceLock<Instant> = OnceLock::new();
        *MIN.get_or_init(|| find_limit(Instant::now(), Instant::checked_sub))
    }

    fn saturating_add(self, duration: Duration) -> Self {
        self.checked_add(duration).unwrap_or_else(Self::max_value)
    }

    fn saturating_sub(self, duration: Duration) -> Self {
        self.checked_sub(duration).unwrap_or_else(Self::min_value)
    }

    fn saturating_duration_since(self, earlier: Self) -> Duration {
        Instant::saturating_duration_since(&self, earlier)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn system_time_limits_and_saturation() {
        let max = SystemTime::max_value();
        let min = SystemTime::min_value();
        assert!(max >= SystemTime::UNIX_EPOCH);
        assert!(min <= SystemTime::UNIX_EPOCH);
        assert_eq!(max.saturating_add(Duration::from_secs(1)), max);
        assert_eq!(min.saturating_sub(Duration::from_secs(1)), min);
        assert!(max.saturating_duration_since(SystemTime::UNIX_EPOCH) >= Duration::ZERO);
        assert_eq!(
            SystemTime::UNIX_EPOCH.saturating_duration_since(max),
            Duration::ZERO
        );
    }

    #[test]
    fn instant_limits_and_saturation() {
        let now = Instant::now();
        let max = Instant::max_value();
        let min = Instant::min_value();
        assert!(max >= now);
        assert!(min <= now);
        assert_eq!(max.saturating_add(Duration::from_secs(1)), max);
        assert_eq!(min.saturating_sub(Duration::from_secs(1)), min);
        assert_eq!(now.saturating_duration_since(max), Duration::ZERO);
    }

    #[test]
    fn find_limit_terminates_with_windows_100ns_filetime_granularity() {
        // Simulate Windows FILETIME: u64 of 100 ns ticks where sub-100ns steps truncate to 0.
        let max_ticks: u64 = 10_000_000_000;
        let lim = find_limit(0u64, |cur: &u64, dur: Duration| {
            let ticks = (dur.as_nanos() / 100) as u64;
            cur.checked_add(ticks).filter(|&v| v <= max_ticks)
        });
        assert_eq!(lim, max_ticks);
    }
}
