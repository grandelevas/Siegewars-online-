import Foundation

/// Continuous 12-hour village clock: 6 hours of day, then 6 hours of night.
public enum DayNightCycle {
    public static let daySeconds: Double = 6 * 3600
    public static let nightSeconds: Double = 6 * 3600
    public static let cycleSeconds: Double = daySeconds + nightSeconds

    public enum Phase: String, Sendable, Equatable {
        case day
        case night
    }

    public struct RGB: Equatable, Sendable {
        public var r: Double
        public var g: Double
        public var b: Double

        public init(_ r: Double, _ g: Double, _ b: Double) {
            self.r = r
            self.g = g
            self.b = b
        }

        public var luminance: Double {
            0.2126 * r + 0.7152 * g + 0.0722 * b
        }

        public static func lerp(_ a: RGB, _ b: RGB, t: Double) -> RGB {
            let u = min(1, max(0, t))
            return RGB(
                a.r + (b.r - a.r) * u,
                a.g + (b.g - a.g) * u,
                a.b + (b.b - a.b) * u
            )
        }
    }

    public struct Sample: Equatable, Sendable {
        public var phase: Phase
        public var cycleTime: Double
        public var phaseTime: Double
        public var phaseProgress: Double
        public var cycleProgress: Double
        public var daylight: Double
        public var sunElevation: Double
        public var sunAzimuth: Double
        public var keyEulerX: Double
        public var keyEulerY: Double
        public var keyColor: RGB
        public var keyIntensity: Double
        public var ambientColor: RGB
        public var ambientIntensity: Double
        public var fillColor: RGB
        public var fillIntensity: Double
        public var skyColor: RGB
        public var fogColor: RGB
        public var environmentIntensity: Double
        public var exposureOffset: Double
    }

    public static func wrappedCycleTime(_ gameTime: Double) -> Double {
        let time = gameTime.isFinite ? max(0, gameTime) : 0
        let wrapped = time.truncatingRemainder(dividingBy: cycleSeconds)
        return wrapped >= 0 ? wrapped : wrapped + cycleSeconds
    }

    public static func phase(at gameTime: Double) -> Phase {
        wrappedCycleTime(gameTime) < daySeconds ? .day : .night
    }

    public static func isNight(at gameTime: Double) -> Bool {
        phase(at: gameTime) == .night
    }

    public static func civiliansMayWork(at gameTime: Double) -> Bool {
        !isNight(at: gameTime)
    }

    /// Seconds remaining until the current day or night phase ends.
    public static func secondsUntilPhaseChange(at gameTime: Double) -> Double {
        let cycleTime = wrappedCycleTime(gameTime)
        if cycleTime < daySeconds {
            return max(0.0001, daySeconds - cycleTime)
        }
        return max(0.0001, cycleSeconds - cycleTime)
    }

    /// Daytime seconds inside `[start, start + duration]`. Night hours contribute 0.
    public static func daylightSeconds(from start: Double, duration: Double) -> Double {
        let safeStart = start.isFinite ? max(0, start) : 0
        var remaining = duration.isFinite ? max(0, duration) : 0
        var cursor = safeStart
        var daylight = 0.0
        var guardSteps = 0
        while remaining > 0.0001 && guardSteps < 10_000 {
            let slice = min(remaining, secondsUntilPhaseChange(at: cursor))
            if civiliansMayWork(at: cursor) {
                daylight += slice
            }
            cursor += slice
            remaining -= slice
            guardSteps += 1
        }
        return daylight
    }

    public static func sample(at gameTime: Double) -> Sample {
        let cycleTime = wrappedCycleTime(gameTime)
        let phase: Phase = cycleTime < daySeconds ? .day : .night
        let phaseTime = phase == .day ? cycleTime : cycleTime - daySeconds
        let phaseProgress = phaseTime / (phase == .day ? daySeconds : nightSeconds)
        let cycleProgress = cycleTime / cycleSeconds

        let daylight: Double
        let sunElevation: Double
        if phase == .day {
            // 0 at dawn, 1 at midday, 0 at dusk.
            daylight = sin(phaseProgress * .pi)
            sunElevation = daylight
        } else {
            daylight = 0.18 + 0.10 * sin(phaseProgress * .pi)
            sunElevation = 0.22 + 0.28 * sin(phaseProgress * .pi)
        }

        let sunAzimuth: Double
        if phase == .day {
            sunAzimuth = -0.95 + phaseProgress * 1.90
        } else {
            sunAzimuth = 2.15 + phaseProgress * 1.10
        }

        let keyEulerX = -0.28 - 0.92 * sunElevation
        let keyEulerY = sunAzimuth

        let dawnKey = RGB(1.00, 0.72, 0.42)
        let noonKey = RGB(1.00, 0.94, 0.78)
        let duskKey = RGB(1.00, 0.62, 0.38)
        let moonKey = RGB(0.62, 0.74, 0.98)

        let keyColor: RGB
        if phase == .day {
            if phaseProgress < 0.5 {
                keyColor = RGB.lerp(dawnKey, noonKey, t: phaseProgress * 2)
            } else {
                keyColor = RGB.lerp(noonKey, duskKey, t: (phaseProgress - 0.5) * 2)
            }
        } else {
            keyColor = moonKey
        }

        let keyIntensity: Double
        if phase == .day {
            keyIntensity = 720 + 620 * daylight
        } else {
            keyIntensity = 540 + 80 * sin(phaseProgress * .pi)
        }

        let dawnAmbient = RGB(0.78, 0.62, 0.48)
        let noonAmbient = RGB(0.55, 0.66, 0.82)
        let duskAmbient = RGB(0.72, 0.52, 0.46)
        let nightAmbient = RGB(0.38, 0.48, 0.72)

        let ambientColor: RGB
        if phase == .day {
            if phaseProgress < 0.5 {
                ambientColor = RGB.lerp(dawnAmbient, noonAmbient, t: phaseProgress * 2)
            } else {
                ambientColor = RGB.lerp(noonAmbient, duskAmbient, t: (phaseProgress - 0.5) * 2)
            }
        } else {
            ambientColor = nightAmbient
        }

        let ambientIntensity: Double
        if phase == .day {
            ambientIntensity = 300 + 120 * daylight
        } else {
            ambientIntensity = 310 + 30 * sin(phaseProgress * .pi)
        }

        let fillColor: RGB
        let fillIntensity: Double
        if phase == .day {
            fillColor = RGB(0.62, 0.74, 0.95)
            fillIntensity = 180 + 50 * daylight
        } else {
            fillColor = RGB(0.98, 0.72, 0.42)
            fillIntensity = 260 + 40 * sin(phaseProgress * .pi)
        }

        let dawnSky = RGB(0.92, 0.68, 0.46)
        let noonSky = RGB(0.62, 0.78, 0.92)
        let duskSky = RGB(0.86, 0.48, 0.38)
        let nightSky = RGB(0.16, 0.22, 0.38)

        let skyColor: RGB
        if phase == .day {
            if phaseProgress < 0.18 {
                skyColor = RGB.lerp(dawnSky, noonSky, t: phaseProgress / 0.18)
            } else if phaseProgress > 0.82 {
                skyColor = RGB.lerp(noonSky, duskSky, t: (phaseProgress - 0.82) / 0.18)
            } else {
                skyColor = noonSky
            }
        } else if phaseProgress < 0.12 {
            skyColor = RGB.lerp(duskSky, nightSky, t: phaseProgress / 0.12)
        } else if phaseProgress > 0.88 {
            skyColor = RGB.lerp(nightSky, dawnSky, t: (phaseProgress - 0.88) / 0.12)
        } else {
            skyColor = nightSky
        }

        let environmentIntensity = phase == .day ? (0.95 + 0.25 * daylight) : 0.72
        let exposureOffset = phase == .day ? (0.18 + 0.06 * daylight) : 0.34

        return Sample(
            phase: phase,
            cycleTime: cycleTime,
            phaseTime: phaseTime,
            phaseProgress: phaseProgress,
            cycleProgress: cycleProgress,
            daylight: daylight,
            sunElevation: sunElevation,
            sunAzimuth: sunAzimuth,
            keyEulerX: keyEulerX,
            keyEulerY: keyEulerY,
            keyColor: keyColor,
            keyIntensity: keyIntensity,
            ambientColor: ambientColor,
            ambientIntensity: ambientIntensity,
            fillColor: fillColor,
            fillIntensity: fillIntensity,
            skyColor: skyColor,
            fogColor: skyColor,
            environmentIntensity: environmentIntensity,
            exposureOffset: exposureOffset
        )
    }

    public static func clockText(gameTime: Double) -> String {
        formatHMS(sample(at: gameTime).phaseTime, includeSeconds: false)
    }

    public static func phaseLabel(gameTime: Double) -> String {
        phase(at: gameTime) == .day ? "Dzień" : "Noc"
    }

    public static func villageDayNumber(ageSeconds: Double) -> Int {
        let age = ageSeconds.isFinite ? max(0, ageSeconds) : 0
        return Int(age / cycleSeconds) + 1
    }

    public static func villageDayText(ageSeconds: Double) -> String {
        "Dzień \(villageDayNumber(ageSeconds: ageSeconds))"
    }

    public static func villageAgeText(ageSeconds: Double) -> String {
        let age = ageSeconds.isFinite ? max(0, ageSeconds) : 0
        let day = villageDayNumber(ageSeconds: age)
        let cycleTime = wrappedCycleTime(age)
        return "Dzień \(day) · \(formatHMS(cycleTime, includeSeconds: false))"
    }

    public static func compactAgeText(ageSeconds: Double) -> String {
        let age = ageSeconds.isFinite ? max(0, ageSeconds) : 0
        let totalHours = Int(age / 3600)
        let days = totalHours / 24
        let hours = totalHours % 24
        if days > 0 {
            return "Wiek: \(days)d \(hours)h"
        }
        if hours > 0 {
            return "Wiek: \(hours)h"
        }
        let minutes = Int(age / 60)
        return "Wiek: \(minutes)m"
    }

    public static func formatHMS(_ seconds: Double, includeSeconds: Bool) -> String {
        let total = max(0, Int(seconds.isFinite ? seconds : 0))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if includeSeconds {
            return String(format: "%02d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", h, m)
    }
}
