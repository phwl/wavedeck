// GUI LAYER
// The radio's memory channels (MEM) and band stacking registers (BSR), as two buttons in
// the band bar that open popovers.
//   MEM: reads a group's channels from the radio, recalls one (memory mode), returns to the
//        VFO, and stores the VFO's frequency and mode in a channel.
//   BSR: the radio's three most recent settings on the current band; tap one to go there.

import SwiftUI

struct MemoryButtons: View {
    @ObservedObject var store: RadioStore
    @State private var showingMemories = false
    @State private var showingStack = false

    var body: some View {
        HStack(spacing: 6) {
            if !store.profile.bandStackCodes.isEmpty {
                Button("BSR") {
                    if let band = store.rig.band { store.readBandStack(band) }
                    showingStack = true
                }
                .buttonStyle(.bordered)
                .tint(.secondary)
                .disabled(store.rig.band.flatMap { store.profile.bandStackCodes[$0.name] } == nil)
                .help("Band stacking registers: the radio's recent settings on this band")
                .popover(isPresented: $showingStack, arrowEdge: .bottom) {
                    BandStackList(store: store)
                }
            }
            if store.profile.memoryChannelCount > 0 {
                Button("MEM") { showingMemories = true }
                    .buttonStyle(.bordered)
                    .tint(store.rig.memoryMode ? .accentColor : .secondary)
                    .help("Memory channels")
                    .popover(isPresented: $showingMemories, arrowEdge: .bottom) {
                        MemoryList(store: store)
                    }
            }
        }
        .disabled(!store.rig.isConnected)
        .fixedSize()
    }
}

private struct BandStackList: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Band stack \(store.rig.band?.name ?? "")").font(.headline)
            ForEach(1...3, id: \.self) { register in
                if let entry = store.rig.bandStack[register] {
                    Button {
                        store.recall(entry)
                    } label: {
                        HStack {
                            Text("\(register)").foregroundStyle(.secondary)
                            Text(VFOControl.fullFrequency(entry.frequencyHz)).monospacedDigit()
                            Spacer()
                            Text(entry.mode.name + (entry.dataMode ? "-D" : "") + "  FIL\(entry.filter)")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text("\(register)  —").foregroundStyle(.secondary)
                }
            }
            Text("1 is the most recent. The radio updates these when its own band keys are used.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(width: 320)
    }
}

private struct MemoryList: View {
    @ObservedObject var store: RadioStore
    @State private var group = 0
    @State private var storeChannel = 0
    @State private var confirmingStore = false

    var body: some View {
        let rig = store.rig
        let filled = rig.memories.values.filter { !$0.isEmpty }.sorted { $0.channel < $1.channel }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Memories").font(.headline)
                Spacer()
                if rig.memoryMode {
                    Button("Back to VFO") { store.leaveMemoryMode() }
                        .controlSize(.small)
                }
            }

            HStack(spacing: 10) {
                Stepper("Group \(group)", value: $group, in: 0...max(0, store.profile.memoryGroupCount - 1))
                    .fixedSize()
                Button("Read") { store.readMemories(group: group) }
                    .help("Read the group's \(store.profile.memoryChannelCount) channels from the radio (a few seconds)")
                Text("\(rig.memoryGroup == group ? rig.memories.count : 0)/\(store.profile.memoryChannelCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if rig.memoryGroup == group {
                        ForEach(filled) { memory in
                            memoryRow(memory, selected: rig.memoryMode && rig.memoryChannel == memory.channel)
                        }
                    }
                }
            }
            .frame(height: 220)
            .overlay {
                if rig.memoryGroup != group || filled.isEmpty {
                    Text(rig.memoryGroup == group && rig.memories.count == store.profile.memoryChannelCount
                         ? "No channels in this group." : "Tap Read to list this group's channels.")
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack(spacing: 10) {
                Stepper("Channel \(storeChannel)", value: $storeChannel,
                        in: 0...max(0, store.profile.memoryChannelCount - 1))
                    .fixedSize()
                Button("Store VFO") {
                    if isEmpty(storeChannel) { save() } else { confirmingStore = true }
                }
                .disabled(rig.memoryMode)
                .help("Write the VFO's frequency and mode into this channel")
            }
            .confirmationDialog("Replace channel \(storeChannel)?", isPresented: $confirmingStore) {
                Button("Replace", role: .destructive) { save() }
            } message: {
                Text(overwriteMessage)
            }
            if rig.memoryMode {
                Text("Return to the VFO before storing.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(width: 380)
        .disabled(!store.rig.isConnected)
        .onAppear { group = rig.memoryGroup }
    }

    private func memoryRow(_ memory: MemoryChannel, selected: Bool) -> some View {
        Button {
            store.recallMemory(group: group, channel: memory.channel)
        } label: {
            HStack(spacing: 10) {
                Text(String(format: "%02d", memory.channel)).foregroundStyle(.secondary)
                Text(memory.frequencyHz.map(VFOControl.fullFrequency) ?? "").monospacedDigit()
                Text(memory.mode?.name ?? "").foregroundStyle(.secondary)
                Text(memory.name).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .tint(selected ? .accentColor : .secondary)
    }

    /// Known to be empty (read from the radio). An unread channel counts as not empty, so
    /// storing asks first.
    private func isEmpty(_ channel: Int) -> Bool {
        store.rig.memoryGroup == group && store.rig.memories[channel]?.isEmpty == true
    }

    private var overwriteMessage: String {
        guard store.rig.memoryGroup == group, let memory = store.rig.memories[storeChannel],
              let hz = memory.frequencyHz else {
            return "This channel has not been read from the radio, so it may hold a frequency."
        }
        return "It holds \(VFOControl.fullFrequency(hz)) \(memory.mode?.name ?? "") \(memory.name)."
    }

    private func save() {
        store.storeMemory(group: group, channel: storeChannel)
    }
}
