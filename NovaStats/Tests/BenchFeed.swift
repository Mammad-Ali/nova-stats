import Foundation
import Metal

// what a benchmark is doing right now. the workers write it, the stage on screen
// reads it, and nothing in here is made up for the show
final class BenchFeed {
    static let shared = BenchFeed()

    enum Act: Equatable {
        case threads(CPUKernel, count: Int)
        case picture
        case batches
        case scene
        case matrix
        case video
        case copy
        case write
        case read
    }

    struct Snapshot {
        var act: Act?
        var work = 0.0 // in the test's own unit since the act began, for the live speed
        var lanes: [Double] = [] // finished blocks, one lane per thread
        var tiles: [Int] = [] // which square each core is drawing, -1 for none
        var pass = 0
        var id = 0 // goes up with every new act
    }

    private let lock = NSCondition()
    private var state = Snapshot()
    private var stopped = false
    private var picture: MTLTexture?
    private var heights: [Float] = []

    var cancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return stopped
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        stopped = false
        picture = nil
        heights = []
        state = Snapshot(id: state.id + 1)
    }

    func cancel() {
        lock.lock(); defer { lock.unlock() }
        stopped = true
        lock.broadcast()
    }

    // sleeps, but wakes up right away when the benchmark is stopped
    func wait(_ seconds: Double) {
        let end = Date(timeIntervalSinceNow: seconds)
        lock.lock(); defer { lock.unlock() }
        while !stopped && lock.wait(until: end) {}
    }

    func begin(_ act: Act, lanes: Int = 1) {
        lock.lock(); defer { lock.unlock() }
        state = Snapshot(act: act, lanes: Array(repeating: 0, count: lanes), id: state.id + 1)
        picture = nil
    }

    // between two tests
    func rest() {
        lock.lock(); defer { lock.unlock() }
        state = Snapshot(id: state.id + 1)
        picture = nil
    }

    func add(_ work: Double, blocks: Double = 1, lane: Int = 0) {
        lock.lock(); defer { lock.unlock() }
        state.work += work
        if lane < state.lanes.count { state.lanes[lane] += blocks }
    }

    func setTile(_ tile: Int, worker: Int, pass: Int) {
        lock.lock(); defer { lock.unlock() }
        while state.tiles.count <= worker { state.tiles.append(-1) }
        state.tiles[worker] = tile
        state.pass = max(state.pass, pass)
    }

    func show(_ texture: MTLTexture?) {
        lock.lock(); defer { lock.unlock() }
        picture = texture
    }

    // the heights the matrix blocks grow to, taken from the real result
    func setHeights(_ values: [Float]) {
        lock.lock(); defer { lock.unlock() }
        heights = values
    }

    func read() -> (state: Snapshot, picture: MTLTexture?, heights: [Float]) {
        lock.lock(); defer { lock.unlock() }
        return (state, picture, heights)
    }
}
