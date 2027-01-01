import SwiftUI

private struct ScanControl: View {
    let busy: Bool
    let scanned: Bool
    let action: () -> Void
    @LocalState private var over = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Button(action:action) {
            ZStack {
                Circle().fill(.white.opacity(0.18))
                    .overlay(Circle().strokeBorder(.white.opacity(0.58),lineWidth:1))
                    .frame(width:122,height:122)
                Circle().fill(LinearGradient(colors:[Color(red:0.23,green:0.9,blue:0.91),
                    Color(red:0.05,green:0.58,blue:0.85),.indigo],startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay(Circle().strokeBorder(.white.opacity(0.65),lineWidth:2))
                    .shadow(color:.blue.opacity(over ? 0.42 : 0.23),radius:over ? 15 : 9,y:5)
                    .frame(width:108,height:108)
                VStack(spacing:5) {
                    if busy { ProgressView().controlSize(.small).colorScheme(.dark) }
                    else {
                        Image(systemName:scanned ? "arrow.clockwise" : "sparkles")
                            .font(.system(size:25,weight:.medium))
                            .rotationEffect(.degrees(over && !reduce ? 12 : 0))
                    }
                    Text(busy ? "Working" : scanned ? "Scan again" : "Scan")
                        .font(.system(size:scanned ? 14 : 17,weight:.semibold,design:.rounded))
                }.foregroundStyle(.white)
            }.contentShape(Circle())
        }.buttonStyle(.plain).disabled(busy)
            .scaleEffect(over && !reduce && !busy ? 1.045 : 1)
            .onHover { value in withAnimation(reduce ? nil : .snappy(duration:0.24)) { over = value } }
            .help("Scan for items to review. Nothing is deleted by scanning.")
    }
}

struct CleanupView: View {
    @ObservedObject var cleaner: Cleaner
    @LocalState private var confirm = false
    private var intro: some View {
        VStack(spacing:16) {
            HStack(spacing:22) {
                ScanControl(busy:cleaner.busy,scanned:cleaner.scanned) { cleaner.scan() }
                VStack(alignment:.leading,spacing:7) {
                    Text(cleaner.busy ? "Checking files…" : cleaner.scanned ? "Scan complete" : "Find files to review")
                        .font(.system(size:24,weight:.bold,design:.rounded))
                    Text("Check local Trash and SysEye’s own temporary files older than seven days. Choose what to remove after the scan.")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Label("Deletion always requires confirmation",systemImage:"checkmark.shield.fill")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                }
                Spacer(minLength:0)
            }.padding(.horizontal,26).padding(.vertical,cleaner.scanned || cleaner.busy ? 20 : 38)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background { Aurora(accent:.cyan).clipShape(RoundedRectangle(cornerRadius:24)) }
                .overlay(RoundedRectangle(cornerRadius:24).strokeBorder(.white.opacity(0.3)))
            if !cleaner.scanned && !cleaner.busy {
                HStack(spacing:14) {
                    scope("Local Trash","Review files and folders already in the Trash.","trash.fill",.indigo)
                    scope("SysEye temporary files","Only files created by SysEye more than a week ago.","clock.fill",.teal)
                }
                Text("Browser caches, project directories and cloud storage are outside the scan.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
    private func scope(_ name:String,_ detail:String,_ symbol:String,_ tint:Color) -> some View {
        HStack(spacing:13) {
            MeterBadge(symbol:symbol,tint:tint,side:38)
            VStack(alignment:.leading,spacing:4) {
                Text(name).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            Spacer()
        }.padding(18).frame(maxWidth:.infinity,minHeight:98)
            .background(tint.opacity(0.055),in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).strokeBorder(tint.opacity(0.14)))
    }
    var body: some View {
        let chosen = cleaner.chosen
        let size = bytes(Double(chosen.reduce(0){ $0+$1.item.size }))
        VStack(alignment:.leading,spacing:14) {
            if !cleaner.scanned && !cleaner.busy { Spacer() }
            intro
            if !cleaner.message.isEmpty { Text(cleaner.message).foregroundStyle(.secondary) }
            if cleaner.busy || !cleaner.scanned {
                Spacer()
            } else if cleaner.entries.isEmpty {
                ContentUnavailableView("No items to review",systemImage:"checkmark.shield",
                    description:Text("No eligible files were found in the locations SysEye could read."))
            } else {
                HStack {
                    Text("\(cleaner.entries.count) items for review").font(.headline)
                    Spacer()
                    Text(bytes(Double(cleaner.entries.reduce(0){$0+$1.item.size}))).monospacedDigit()
                }
                List(cleaner.entries) { entry in
                    HStack(spacing:12) {
                        Toggle("",isOn:Binding(get:{cleaner.selected.contains(entry.id)},set:{ value in
                            if value { cleaner.selected.insert(entry.id) } else { cleaner.selected.remove(entry.id) }
                        })).labelsHidden().accessibilityLabel(entry.item.name)
                        Image(systemName:entry.item.children == nil ? "doc" : "folder").foregroundStyle(.secondary)
                        VStack(alignment:.leading,spacing:3) {
                            Text(entry.item.name).lineLimit(1).truncationMode(.middle).help(entry.item.name)
                            Text(entry.area.title).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(bytes(Double(entry.item.size))).monospacedDigit()
                    }.padding(.vertical,5)
                }.scrollContentBackground(.hidden)
            }
            if !cleaner.busy && !cleaner.entries.isEmpty {
                Divider()
                HStack {
                    Text("\(chosen.count) selected  •  \(size)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Delete Selected…",role:.destructive) { confirm = true }
                        .controlSize(.large).disabled(chosen.isEmpty)
                }
            }
        }.alert("Permanently delete \(chosen.count) selected items?",isPresented:$confirm) {
            Button("Cancel",role:.cancel) {}
            Button("Delete Permanently",role:.destructive) { cleaner.scan(removing:chosen) }
        } message: { Text("This will remove \(size), including the contents of selected folders. You can’t undo this.") }
    }
}
