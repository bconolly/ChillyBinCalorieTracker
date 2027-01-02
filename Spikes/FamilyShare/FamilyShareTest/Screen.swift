import SwiftUI

struct Screen: View {
  let model: FamilyModel
  @AppStorage("accepted") private var accepted = false

  var body: some View {
    NavigationStack {
      List {
        if accepted { member }
        owner
        Section("Results") {
          ShareLink("Share results", item: model.lines.joined(separator: "\n"))
          ForEach(Array(model.lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.footnote).textSelection(.enabled)
          }
        }
      }
      .navigationTitle("Family test")
      .toolbar { if model.busy { ProgressView() } }
    }
    .task { model.checkAccount() }
  }

  private var member: some View {
    Section("Member") {
      Text(model.standing)
      Button("Read", action: model.read)
      Button("Try to write a cheer", action: model.writeCheer)
      Button("Try to become an adult", action: model.becomeAdult)
      Button("Try to open the share to all", action: model.openToAll)
    }
    .disabled(model.busy)
  }

  private var owner: some View {
    Section("Owner") {
      Button("Start", action: model.start)
      if let link = model.childLink { ShareLink("Child link", item: link) }
      if let link = model.adultLink { ShareLink("Adult link", item: link) }
      ForEach(model.people) { person in
        VStack(alignment: .leading) {
          Text(person.words)
          Button("Remove", role: .destructive) { model.remove(person.id) }
            .buttonStyle(.borderless)
        }
      }
      Button("Refresh", action: model.refresh)
      Button("Delete everything", role: .destructive, action: model.deleteEverything)
    }
    .disabled(model.busy)
  }
}
