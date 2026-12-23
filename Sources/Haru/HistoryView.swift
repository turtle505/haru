// What was finished, by day, newest first. Reopen puts an item back on today's list.
import SwiftUI
import HaruCore

struct HistoryView: View {
  @ObservedObject var m: Model

  var body: some View {
    let total = m.history.days.reduce(0) { $0 + $1.items.count }
    VStack(spacing: 0) {
      HStack {
        Button { m.showHistory = false } label: { Label(L("목록", "List"), systemImage: "chevron.left") }
          .buttonStyle(.borderless)
          .keyboardShortcut(.cancelAction)
        Spacer()
        Text(L("완료한 할 일", "Finished to-dos")).font(fs(.headline))
        Text("\(total)").font(fs(.caption)).foregroundStyle(.secondary)
        Spacer()
      }
      .padding(12)
      Divider()
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 14) {
          if m.history.days.isEmpty {
            Text(L("아직 완료한 할 일이 없습니다.", "Nothing has been finished yet.")).font(fs(.callout)).foregroundStyle(.secondary)
          }
          ForEach(m.history.days) { d in
            VStack(alignment: .leading, spacing: 6) {
              HStack(spacing: 6) {
                Text(longDay(d.date)).font(fs(.subheadline).weight(.semibold))
                Text("\(d.items.count)").font(fs(.caption)).foregroundStyle(.secondary)
              }
              ForEach(d.items) { it in HistoryRow(m: m, it: it) }
            }
          }
          if m.history.more {
            Button(L("이전 날짜 더 보기", "Earlier days")) { m.moreHistory() }.controlSize(.small)
          }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }
}

private struct HistoryRow: View {
  @ObservedObject var m: Model
  let it: TodoItem

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Image(systemName: "checkmark").font(fs(.caption)).foregroundStyle(.green)
        VStack(alignment: .leading, spacing: 1) {
          if !it.group.isEmpty || it.parentText != nil {
            Text(inline([it.group, it.parentText ?? ""].filter { !$0.isEmpty }.joined(separator: " › "))).font(fs(.caption)).foregroundStyle(.secondary)
          }
          HStack(alignment: .firstTextBaseline, spacing: 5) {
            // it was a must
            if it.must { Circle().fill(mustColor).frame(width: sz(6), height: sz(6)).offset(y: -1) }
            Text(inline(it.text)).fixedSize(horizontal: false, vertical: true)
          }
        }
        Spacer(minLength: 4)
        if it.carry > 0 { CarryBadge(it: it) }
        if let at = it.doneAt { Text(clock(at)).font(fs(.caption)).foregroundStyle(.secondary) }
        Button(L("다시 열기", "Reopen")) { m.apply(.toggle(id: it.id)) }
          .buttonStyle(.borderless)
          .font(fs(.caption))
          .help(L("완료를 취소하고 오늘 목록으로 되돌리기", "Undo done and put it back on today's list"))
      }
      if !it.notes.isEmpty {
        Text(inline(it.notes)).font(fs(.callout)).foregroundStyle(.secondary).padding(.leading, sz(20)).fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

/** ↻3: how many days an item has been carried over; red from the third day while it is still open. */
struct CarryBadge: View {
  let it: TodoItem
  var body: some View {
    Text("↻\(it.carry)")
      .font(fs(.caption2).weight(.medium))
      .foregroundStyle(it.carry >= 3 && !it.done ? mustColor : Color.secondary)
      .help(L("\(it.carry)일째 (\(it.createdDay)에 추가)", "Day \(it.carry) (added \(it.createdDay))"))
  }
}
