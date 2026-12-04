import CoreGraphics
import ImageIO
import Testing
@testable import BeatTheiPhone

struct GameRulesTests {

    // MARK: Winner logic: all 9 combinations

    @Test(arguments: [
        (Move.rock, Move.rock, Outcome.draw),
        (.rock, .paper, .iPhoneWins),
        (.rock, .scissors, .playerWins),
        (.paper, .rock, .playerWins),
        (.paper, .paper, .draw),
        (.paper, .scissors, .iPhoneWins),
        (.scissors, .rock, .iPhoneWins),
        (.scissors, .paper, .playerWins),
        (.scissors, .scissors, .draw),
    ])
    func outcome(player: Move, iPhone: Move, expected: Outcome) {
        #expect(GameRules.outcome(player: player, iPhone: iPhone) == expected)
    }

    @Test(arguments: Move.allCases)
    func counterMoveAlwaysWins(move: Move) {
        #expect(GameRules.outcome(player: move, iPhone: move.beatenBy) == .iPhoneWins)
        #expect(move.beats.beatenBy == move)
    }

    @Test func scoreCountsWinsButNotDraws() {
        var score = Score()
        score.record(.playerWins)
        score.record(.iPhoneWins)
        score.record(.iPhoneWins)
        score.record(.draw)
        #expect(score == Score(player: 1, iPhone: 2))
    }

    // MARK: Label normalization

    @Test(arguments: [
        ("Rock", Move.rock),
        ("rock", .rock),
        ("  PAPER ", .paper),
        ("Scissors\n", .scissors),
        ("sCiSsOrS", .scissors),
    ])
    func knownLabels(label: String, expected: Move) {
        #expect(Move(label: label) == expected)
    }

    @Test(arguments: ["", "hand", "Scissor", "rock-paper", "0"])
    func unknownLabelsAreIgnored(label: String) {
        #expect(Move(label: label) == nil)
    }

    // MARK: Box conversion

    @Test func visionRectIsFlippedToTopLeft() {
        let vision = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
        let flipped = BoxGeometry.topLeftRect(fromVisionRect: vision)
        #expect(flipped.minX.isClose(to: 0.1))
        #expect(flipped.minY.isClose(to: 0.4)) // 1 - 0.2 - 0.4
        #expect(flipped.width.isClose(to: 0.3))
        #expect(flipped.height.isClose(to: 0.4))
    }

    @Test func leftMirroredIsATranspose() {
        let vision = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4) // top-left: (0.1, 0.4, 0.3, 0.4)
        let device = BoxGeometry.metadataRect(fromVisionRect: vision, orientation: .leftMirrored)
        #expect(device.minX.isClose(to: 0.4))
        #expect(device.minY.isClose(to: 0.1))
        #expect(device.width.isClose(to: 0.4))
        #expect(device.height.isClose(to: 0.3))
    }

    @Test func rightIsTurnedBack() {
        let vision = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4) // top-left: (0.1, 0.4, 0.3, 0.4)
        let device = BoxGeometry.metadataRect(fromVisionRect: vision, orientation: .right)
        #expect(device.minX.isClose(to: 0.4))
        #expect(device.minY.isClose(to: 0.6)) // 1 - 0.1 - 0.3
        #expect(device.width.isClose(to: 0.4))
        #expect(device.height.isClose(to: 0.3))
    }

    @Test func intersectionOverUnion() {
        let a = CGRect(x: 0, y: 0, width: 2, height: 2)
        let b = CGRect(x: 1, y: 0, width: 2, height: 2) // overlap 2, union 6
        #expect(abs(BoxGeometry.intersectionOverUnion(a, b) - 1.0 / 3.0) < 0.000_1)
        #expect(BoxGeometry.intersectionOverUnion(a, a).isClose(to: 1))
        #expect(BoxGeometry.intersectionOverUnion(a, CGRect(x: 5, y: 5, width: 1, height: 1)) == 0)
    }

    @Test func distinctHandsDropsDuplicatesAndFaintBoxes() {
        let rock = Detection(move: .rock, confidence: 0.9, normalizedRect: CGRect(x: 0.1, y: 0.1, width: 0.4, height: 0.4))
        // Same fist, second guess: overlaps the rock box almost completely.
        let samePaper = Detection(move: .paper, confidence: 0.5, normalizedRect: CGRect(x: 0.12, y: 0.1, width: 0.4, height: 0.4))
        let otherHand = Detection(move: .scissors, confidence: 0.4, normalizedRect: CGRect(x: 0.6, y: 0.5, width: 0.3, height: 0.3))
        let faint = Detection(move: .rock, confidence: 0.1, normalizedRect: CGRect(x: 0.6, y: 0.0, width: 0.2, height: 0.2))
        let hands = Detection.distinctHands([samePaper, otherHand, faint, rock])
        #expect(hands == [rock, otherHand])
    }

    @Test func aspectFitAndFill() {
        let image = CGSize(width: 1000, height: 500)
        let bounds = CGSize(width: 300, height: 300)
        let fit = BoxGeometry.displayedImageRect(imageSize: image, in: bounds, fill: false)
        #expect(fit == CGRect(x: 0, y: 75, width: 300, height: 150))
        let fill = BoxGeometry.displayedImageRect(imageSize: image, in: bounds, fill: true)
        #expect(fill == CGRect(x: -150, y: 0, width: 600, height: 300))
    }

    @Test func boxMapsIntoDisplayedImage() {
        let imageRect = CGRect(x: 0, y: 75, width: 300, height: 150)
        let vision = CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5) // top-right quarter
        let rect = BoxGeometry.viewRect(fromVisionRect: vision, imageRect: imageRect)
        #expect(rect == CGRect(x: 150, y: 75, width: 150, height: 75))
    }
}

private extension CGFloat {
    func isClose(to other: CGFloat) -> Bool { abs(self - other) < 0.000_1 }
}
