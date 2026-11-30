import Foundation
import Testing
@testable import IslandCore

@Suite("Prompteur")
struct PrompterTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func scrollsAtSpeedAndStopsAtTheEnd() {
        var clock = PrompterClock(speed: 40)
        clock.play(at: t0)
        #expect(clock.offset(at: t0.addingTimeInterval(2), maxOffset: 500) == 80)
        #expect(clock.offset(at: t0.addingTimeInterval(60), maxOffset: 500) == 500)
        #expect(clock.isFinished(at: t0.addingTimeInterval(60), maxOffset: 500))
    }

    @Test func waitsForTheStartDelay() {
        var clock = PrompterClock(speed: 40)
        clock.play(at: t0, after: 2)
        #expect(clock.offset(at: t0.addingTimeInterval(1), maxOffset: 500) == 0)
        #expect(clock.offset(at: t0.addingTimeInterval(3), maxOffset: 500) == 40)
    }

    @Test func pauseKeepsThePosition() {
        var clock = PrompterClock(speed: 50)
        clock.play(at: t0)
        clock.pause(at: t0.addingTimeInterval(2), maxOffset: 500)
        #expect(!clock.isRunning)
        #expect(clock.offset(at: t0.addingTimeInterval(30), maxOffset: 500) == 100)
        clock.play(at: t0.addingTimeInterval(30))
        #expect(clock.offset(at: t0.addingTimeInterval(31), maxOffset: 500) == 150)
    }

    @Test func toggleAtTheEndStartsOver() {
        var clock = PrompterClock(speed: 100)
        clock.play(at: t0)
        clock.pause(at: t0.addingTimeInterval(10), maxOffset: 300)
        clock.toggle(at: t0.addingTimeInterval(11), maxOffset: 300)
        #expect(clock.isRunning)
        #expect(clock.offset(at: t0.addingTimeInterval(11), maxOffset: 300) == 0)
    }

    @Test func nudgeAndSpeedChangeDoNotJump() {
        var clock = PrompterClock(speed: 40)
        clock.play(at: t0)
        clock.nudge(by: -30, at: t0.addingTimeInterval(2), maxOffset: 500)
        #expect(clock.offset(at: t0.addingTimeInterval(2), maxOffset: 500) == 50)
        clock.setSpeed(80, at: t0.addingTimeInterval(2), maxOffset: 500)
        #expect(clock.offset(at: t0.addingTimeInterval(2), maxOffset: 500) == 50)
        #expect(clock.offset(at: t0.addingTimeInterval(3), maxOffset: 500) == 130)
        clock.nudge(by: -1_000, at: t0.addingTimeInterval(3), maxOffset: 500)
        #expect(clock.offset(at: t0.addingTimeInterval(3), maxOffset: 500) == 0)
    }

    @Test func speedStaysInRange() {
        #expect(PrompterClock(speed: 2).speed == 10)
        #expect(PrompterClock(speed: 900).speed == 150)
    }

    @Test func cleansTheScript() {
        let raw = "  Bonjour à tous.  \r\n\r\n\n\n  Je suis Paul.\nÉtudiant à HEC.\n\n"
        #expect(PrompterScript.clean(raw) == "Bonjour à tous.\n\nJe suis Paul.\nÉtudiant à HEC.")
        #expect(PrompterScript.clean(" \n \n") == "")
    }

    @Test func readingTime() {
        #expect(PrompterScript.readingMinutes("") == 0)
        #expect(PrompterScript.readingMinutes("un deux trois") == 1)
        let long = Array(repeating: "mot", count: 420).joined(separator: " ")
        #expect(PrompterScript.readingMinutes(long) == 3)
    }
}
