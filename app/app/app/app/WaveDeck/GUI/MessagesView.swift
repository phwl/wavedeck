// GUI LAYER
//
// APRS messages: conversations on the left, the selected conversation on the right,
// with a field to write to a station. Outgoing messages show whether they have been
// acknowledged.

import SwiftUI

struct MessagesView: View {
    @ObservedObject var center: MessageCenter
    /// This station's call sign, from the Beacon tab (nil until entered).
    let ownCall: String?

    @State private var selected: String?
    @State private var newStation = ""
    @State private var draft = ""
    @State private var problem: String?

    var body: some View {
        HStack(spacing: 0) {
            conversationList
                .frame(width: 240)
            Divider()
            if let station = selected {
                thread(station)
            } else {
                VStack(spacing: 8) {
                    Text(ownCall.map { "Messages to \($0) appear here." }
                         ?? "Enter your call sign on the Beacon tab to send and receive messages.")
                    Text("Choose a conversation, or write to a new station.")
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: Conversations

    private var conversationList: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("New: call sign", text: $newStation)
                    .plainTextEntry()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(openNew)
                Button("Open", action: openNew)
                    .disabled(AX25Address(newStation.trimmingCharacters(in: .whitespaces).uppercased()) == nil)
            }
            .padding(8)
            List {
                ForEach(center.conversations) { c in
                    Button {
                        select(c.id)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.id).bold()
                                Text(c.last.text).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if c.unread > 0 {
                                Text("\(c.unread)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Capsule().fill(Color.red))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(selected == c.id ? Color.accentColor.opacity(0.2) : nil)
                }
                .onDelete { offsets in
                    let ids = offsets.map { center.conversations[$0].id }
                    for id in ids { center.deleteConversation(id) }
                    if let s = selected, ids.contains(s) { selected = nil }
                }
            }
        }
    }

    private func openNew() {
        let call = newStation.trimmingCharacters(in: .whitespaces).uppercased()
        guard let address = AX25Address(call) else { return }
        select(address.text)
        newStation = ""
    }

    private func select(_ station: String) {
        selected = station
        problem = nil
        center.markRead(station)
    }

    // MARK: Thread

    private func thread(_ station: String) -> some View {
        VStack(spacing: 0) {
            Text(station).font(.headline).padding(8)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(center.thread(with: station)) { m in
                            bubble(m).id(m.id)
                        }
                    }
                    .padding()
                }
                .onAppear { scrollToEnd(proxy, station) }
                .onChange(of: center.messages.count) { _, _ in
                    scrollToEnd(proxy, station)
                    center.markRead(station)                // seen while open
                }
            }
            Divider()
            compose(station)
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy, _ station: String) {
        if let last = center.thread(with: station).last { proxy.scrollTo(last.id, anchor: .bottom) }
    }

    private func bubble(_ m: MessageCenter.Message) -> some View {
        HStack {
            if !m.incoming { Spacer(minLength: 60) }
            VStack(alignment: m.incoming ? .leading : .trailing, spacing: 2) {
                Text(m.text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(m.incoming ? Color.secondary.opacity(0.2) : Color.accentColor.opacity(0.25),
                                in: RoundedRectangle(cornerRadius: 10))
                HStack(spacing: 6) {
                    Text(m.time, format: .dateTime.hour().minute())
                    if !m.incoming { Text(statusText(m)) }
                    if !m.incoming && m.status == .failed {
                        Button("Send again") { center.retry(m.id) }
                            .font(.caption2)
                    }
                }
                .font(.caption2)
                .foregroundStyle(m.status == .failed || m.status == .rejected ? Color.orange : Color.secondary)
            }
            if m.incoming { Spacer(minLength: 60) }
        }
    }

    private func statusText(_ m: MessageCenter.Message) -> String {
        switch m.status {
        case .sending: return "sending (\(m.attempts) of \(center.maximumAttempts))"
        case .acknowledged: return "delivered ✓"
        case .rejected: return "rejected"
        case .failed: return "not acknowledged"
        case .received: return ""
        }
    }

    private func compose(_ station: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                TextField("Message", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { send(to: station) }
                Text("\(draft.count)/\(APRSEncoder.maximumMessageLength)")
                    .font(.caption).monospacedDigit()
                    .foregroundStyle(draft.count > APRSEncoder.maximumMessageLength ? Color.orange : Color.secondary)
                Button("Send") { send(to: station) }
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(8)
    }

    private func send(to station: String) {
        problem = center.send(draft, to: station)
        if problem == nil { draft = "" }
    }
}

/// The Packet button's icon, with the number of unread messages.
struct PacketButtonLabel: View {
    @ObservedObject var messages: MessageCenter

    var body: some View {
        Image(systemName: "dot.radiowaves.left.and.right")
            .overlay(alignment: .topTrailing) {
                if messages.unreadTotal > 0 {
                    Text("\(messages.unreadTotal)")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .background(Capsule().fill(Color.red))
                        .offset(x: 10, y: -10)
                }
            }
    }
}
