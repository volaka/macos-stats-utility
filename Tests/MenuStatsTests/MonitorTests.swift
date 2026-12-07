import Foundation
import Testing
@testable import MenuStatsCore

@MainActor private func makeSettings() -> Settings {
    Settings(defaults: UserDefaults(suiteName: UUID().uuidString)!)
}

@MainActor private final class FakeReader: SystemReading {
    var ticks: [CPUTicks] = []
    var cores: [CPUTicks] = []
    var layout: CoreLayout?
    var processes: [Int32: ProcessTimes] = [:]
    var pages: MemoryPages?
    var swapValue: Swap?
    var pressure = MemoryPressure.normal
    var gpuReading: GPUReading?
    var disk = DiskBytes(read: 0, written: 0)
    var volumeList: [Volume] = []
    var net = NetBytes(received: 0, sent: 0)
    var details: NetworkDetails?
    var batteryValue: Battery?

    var cpuTickCalls = 0
    var processCalls = 0
    var volumeCalls = 0

    func cpuTicks() -> CPUTicks? {
        cpuTickCalls += 1
        return ticks.isEmpty ? nil : ticks.removeFirst()
    }
    func coreTicks() -> [CPUTicks] { cores }
    func coreLayout() -> CoreLayout? { layout }
    func processTimes() -> [Int32: ProcessTimes] {
        processCalls += 1
        return processes
    }
    func memoryPages() -> MemoryPages? { pages }
    func swap() -> Swap? { swapValue }
    func memoryPressure() -> MemoryPressure { pressure }
    func gpu() -> GPUReading? { gpuReading }
    func diskBytes() -> DiskBytes { disk }
    func volumes() -> [Volume] {
        volumeCalls += 1
        return volumeList
    }
    func netBytes() -> NetBytes { net }
    func networkDetails() -> NetworkDetails? { details }
    func battery() -> Battery? { batteryValue }
}

@MainActor @Test func ratesUseMeasuredElapsedTime() {
    let reader = FakeReader()
    let monitor = Monitor(settings: makeSettings(), reader: reader)
    reader.net = NetBytes(received: 0, sent: 0)
    monitor.sample(elapsed: 5)
    reader.net = NetBytes(received: 1_000, sent: 500)
    monitor.sample(elapsed: 1)
    #expect(monitor.download == 1_000)
    #expect(monitor.upload == 500)
    #expect(monitor.totalReceived == 1_000)
}

@MainActor @Test func diskRateIsZeroWhenTotalsDropAfterEject() {
    let reader = FakeReader()
    let monitor = Monitor(settings: makeSettings(), reader: reader)
    reader.disk = DiskBytes(read: 10_000, written: 10_000)
    monitor.sample(elapsed: 2)
    reader.disk = DiskBytes(read: 4_000, written: 4_000)
    monitor.sample(elapsed: 2)
    #expect(monitor.diskRead == 0)
    #expect(monitor.diskWrite == 0)
}

@MainActor @Test func disabledMetricIsNotSampledButKeepsHistory() {
    let reader = FakeReader()
    let settings = makeSettings()
    let monitor = Monitor(settings: settings, reader: reader)
    reader.ticks = [.init(user: 0, system: 0, idle: 0, nice: 0), .init(user: 10, system: 0, idle: 10, nice: 0)]
    monitor.sample(elapsed: 1)
    monitor.sample(elapsed: 1)
    #expect(monitor.cpuHistory.values.count == 1)
    settings.setEnabled(false, for: .cpu)
    let calls = reader.cpuTickCalls
    monitor.sample(elapsed: 1)
    #expect(reader.cpuTickCalls == calls)
    #expect(monitor.cpuHistory.values.count == 1)
}

@MainActor @Test func gpuWithoutStatsRecordsNoHistory() {
    let reader = FakeReader()
    reader.gpuReading = GPUReading(name: "Intel", stats: nil)
    let monitor = Monitor(settings: makeSettings(), reader: reader)
    monitor.sample(elapsed: 1)
    #expect(monitor.gpu?.stats == nil)
    #expect(monitor.gpuHistory.values.isEmpty)
}

@MainActor @Test func detailsOnlyReadWhileOpen() {
    let reader = FakeReader()
    let monitor = Monitor(settings: makeSettings(), reader: reader)
    monitor.sample(elapsed: 1)
    #expect(reader.processCalls == 0)
    monitor.detailMetrics = [.cpu]
    monitor.sample(elapsed: 1)
    #expect(reader.processCalls == 1)
}

@MainActor @Test func historiesAreCappedAtHistoryLength() {
    let reader = FakeReader()
    let monitor = Monitor(settings: makeSettings(), reader: reader)
    reader.ticks = (0..<131).map { CPUTicks(user: UInt64($0) * 10, system: 0, idle: UInt64($0) * 10, nice: 0) }
    for _ in 0..<131 { monitor.sample(elapsed: 1) }
    #expect(monitor.cpuHistory.values.count == Monitor.historyLength)
    #expect(monitor.cpuHistory.values.allSatisfy { $0 == 0.5 })
}

@MainActor @Test func volumesReadOnFirstSampleThenThrottled() {
    let reader = FakeReader()
    let monitor = Monitor(settings: makeSettings(), reader: reader)
    monitor.sample(elapsed: 1)
    monitor.sample(elapsed: 1)
    #expect(reader.volumeCalls == 1)
    monitor.sample(elapsed: 30)
    #expect(reader.volumeCalls == 2)
    monitor.refreshVolumes()
    #expect(reader.volumeCalls == 3)
}

@MainActor @Test func monitorRecordsSamplesForEveryHistory() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    let reader = FakeReader()
    reader.ticks = [.init(user: 0, system: 0, idle: 0, nice: 0), .init(user: 10, system: 0, idle: 10, nice: 0)]
    reader.pages = MemoryPages(internal: 10, purgeable: 0, wired: 10, compressed: 0, external: 0)
    reader.batteryValue = nil
    let monitor = Monitor(settings: makeSettings(), reader: reader, memoryTotal: 1_000, store: store, now: { 42 })
    monitor.detailMetrics = Set(Metric.allCases)
    monitor.sample(elapsed: 1)
    reader.disk = DiskBytes(read: 100, written: 200)
    reader.net = NetBytes(received: 300, sent: 400)
    monitor.sample(elapsed: 1)
    await monitor.flushHistory()

    func values(_ series: Series) async -> [Double] {
        await store.recent(series, since: 0, limit: 10).map(\.value)
    }
    #expect(await values(.cpu) == [0.5])
    #expect(await values(.memory).count == 2)
    #expect(await values(.diskRead) == [100])
    #expect(await values(.diskWrite) == [200])
    #expect(await values(.netDown) == [300])
    #expect(await values(.netUp) == [400])
    #expect(await values(.gpu).isEmpty)
    #expect(await store.recent(.cpu, since: 0, limit: 10).first?.ts == 42)
}

@MainActor @Test func monitorRecordsGPUWhenStatsExist() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let store = HistoryStore(url: temp.url)
    let reader = FakeReader()
    reader.gpuReading = GPUReading(name: "M", stats: GPUStats(utilization: 0.25, renderer: nil, tiler: nil))
    let monitor = Monitor(settings: makeSettings(), reader: reader, store: store, now: { 1 })
    monitor.detailMetrics = [.gpu]
    monitor.sample(elapsed: 1)
    await monitor.flushHistory()
    #expect(await store.recent(.gpu, since: 0, limit: 10).map(\.value) == [0.25])
}

@MainActor @Test func samplesTakenBeforeTheStoreOpensAreWritten() async {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let reader = FakeReader()
    reader.pages = MemoryPages(internal: 10, purgeable: 0, wired: 10, compressed: 0, external: 0)
    let monitor = Monitor(
        settings: makeSettings(), reader: reader, pageSize: 1, memoryTotal: 100,
        store: HistoryStore(url: temp.url), now: { 1_000 })
    monitor.sample(elapsed: 2)  // no suspension point yet, so the database is still unopened
    monitor.sample(elapsed: 2)
    #expect(!FileManager.default.fileExists(atPath: temp.url.path))
    await monitor.flushHistory()
    #expect(await HistoryStore(url: temp.url).recent(.memory, since: 0, limit: 10).map(\.value) == [0.2, 0.2])
}

@MainActor @Test func startRestoresBeforeRecordingTheFirstSample() async throws {
    let temp = TempDB()
    defer { withExtendedLifetime(temp) {} }
    let seed = HistoryStore(url: temp.url)
    await seed.append([.init(series: .memory, ts: 999, value: 0.7)])
    await seed.flush()
    let reader = FakeReader()
    reader.pages = MemoryPages(internal: 10, purgeable: 0, wired: 10, compressed: 0, external: 0)
    let monitor = Monitor(
        settings: makeSettings(), reader: reader, pageSize: 1, memoryTotal: 100,
        store: HistoryStore(url: temp.url), now: { 1_000 })
    monitor.start()
    for _ in 0..<500 where monitor.memoryHistory.values.count < 2 {
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(monitor.memoryHistory.values == [0.7, 0.2])
}
