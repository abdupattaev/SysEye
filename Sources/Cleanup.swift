import SwiftUI
import Darwin

enum CleanupError: Error { case unsafe, changed, unavailable }

// Keep the reviewed tree. Never recursively remove a URL or follow links.
struct ReviewedItem: Identifiable, Equatable {
    let name: String
    let device: dev_t
    let inode: ino_t
    let modified: timespec
    let size: Int64
    let children: [ReviewedItem]?
    var id: String { name }
    static func == (a: Self, b: Self) -> Bool {
        a.name.utf8.elementsEqual(b.name.utf8) && a.device == b.device && a.inode == b.inode &&
        a.modified.tv_sec == b.modified.tv_sec && a.modified.tv_nsec == b.modified.tv_nsec &&
        a.size == b.size && a.children == b.children
    }
}

struct CleanupArea {
    let root: URL
    let temporary: Bool
    static let trash = Self(root: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"), temporary:false)
    static let scratch = Self(root: URL.cachesDirectory.appendingPathComponent("app.syseye.monitor/Temporary"), temporary:true)
    var title: String { temporary ? "SysEye temporary files" : "Local Trash" }

    private func directory<T>(_ parent: Int32, _ name: String, _ body: (Int32,stat) throws -> T) throws -> T {
        let fd = openat(parent,name,O_DIRECTORY|O_NOFOLLOW|O_RDONLY|O_CLOEXEC)
        guard fd >= 0 else { throw CleanupError.unavailable }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd,&st) == 0, st.st_uid == getuid() else { throw CleanupError.unsafe }
        return try body(fd,st)
    }
    private func withRoot<T>(_ body: (Int32,stat) throws -> T) throws -> T {
        let path = root.standardizedFileURL
        guard path.resolvingSymlinksInPath().path == path.path else { throw CleanupError.unsafe }
        return try directory(AT_FDCWD,path.path,body)
    }
    private func names(_ fd: Int32) throws -> [String] {
        let copy = dup(fd)
        guard copy >= 0 else { throw CleanupError.unavailable }
        guard let stream = fdopendir(copy) else { close(copy); throw CleanupError.unavailable }
        defer { closedir(stream) }
        var result = [String]()
        while true {
            errno = 0
            guard let ptr = readdir(stream) else {
                if errno != 0 { throw CleanupError.unavailable }
                break
            }
            guard let name = withUnsafeBytes(of: &ptr.pointee.d_name, { String(bytes:$0.prefix(while:{$0 != 0}),encoding:.utf8) })
            else { throw CleanupError.unsafe }
            if name != "." && name != ".." { result.append(name) }
        }
        return result.sorted()
    }
    private func inspect(_ fd: Int32, _ name: String, _ device: dev_t, depth: Int = 0) throws -> ReviewedItem {
        var st = stat()
        guard !name.contains("/"), name != ".", name != "..", depth < 64,
              ![".git",".svn",".hg"].contains(name.lowercased()), !name.lowercased().hasSuffix(".icloud"),
              fstatat(fd,name,&st,AT_SYMLINK_NOFOLLOW) == 0, st.st_dev == device,
              st.st_uid == getuid(), st.st_flags & UInt32(SF_DATALESS) == 0 else { throw CleanupError.unsafe }
        let kind = st.st_mode & S_IFMT
        var children: [ReviewedItem]?
        if kind == S_IFDIR && !temporary {
            children = try directory(fd,name) { sub, info in
                guard info.st_ino == st.st_ino && info.st_dev == device else { throw CleanupError.changed }
                return try names(sub).map { try inspect(sub,$0,device,depth:depth+1) }
            }
        } else {
            guard kind == S_IFREG, st.st_nlink == 1 else { throw CleanupError.unsafe }
            if temporary {
                guard name.hasPrefix("SysEye-"), name.hasSuffix(".tmp"),
                      st.st_mtimespec.tv_sec < time(nil)-7*86400 else { throw CleanupError.unsafe }
            }
        }
        return ReviewedItem(name:name, device:device, inode:st.st_ino, modified:st.st_mtimespec,
                            size:children?.reduce(0){$0+$1.size} ?? st.st_size, children:children)
    }
    func scan() throws -> ([ReviewedItem],Int) {
        if temporary && !FileManager.default.fileExists(atPath:root.path) { return ([],0) }
        return try withRoot { fd, info in
            var eligible = [ReviewedItem](), skipped = 0
            for name in try names(fd) where name != ".DS_Store" && name != ".localized" {
                if let item = try? inspect(fd,name,info.st_dev) { eligible.append(item) }
                else { skipped += 1 }
            }
            return (eligible,skipped)
        }
    }
    func delete(_ item: ReviewedItem) throws {
        try withRoot { fd, info in
            guard try inspect(fd,item.name,info.st_dev) == item else { throw CleanupError.changed }
            try removeReviewed(fd,item)
        }
    }
    private func removeReviewed(_ fd: Int32, _ item: ReviewedItem) throws {
        if let children = item.children {
            try directory(fd,item.name) { sub, info in
                guard info.st_ino == item.inode && info.st_dev == item.device else { throw CleanupError.changed }
                for child in children { try removeReviewed(sub,child) }
            }
        } else {
            guard try inspect(fd,item.name,item.device) == item else { throw CleanupError.changed }
        }
        var st = stat()
        guard fstatat(fd,item.name,&st,AT_SYMLINK_NOFOLLOW) == 0, st.st_ino == item.inode,
              st.st_dev == item.device, unlinkat(fd,item.name,item.children == nil ? 0 : AT_REMOVEDIR) == 0
        else { throw CleanupError.changed }
    }
}

final class Cleaner: ObservableObject {
    struct Entry: Identifiable {
        let area: CleanupArea
        let item: ReviewedItem
        var id: String { area.title + "/" + item.name }
    }
    @Published var entries = [Entry]()
    @Published var selected = Set<String>()
    @Published var busy = false
    @Published var message = ""
    @Published var scanned = false
    var chosen: [Entry] { entries.filter { selected.contains($0.id) } }
    func scan(removing approved: [Entry] = []) {
        guard !busy else { return }
        busy = true
        selected = []
        DispatchQueue.global(qos:.utility).async {
            var failed = 0, results = [Entry](), notes = [String]()
            for entry in approved {
                do { try entry.area.delete(entry.item) } catch { failed += 1 }
            }
            if !approved.isEmpty { notes.append("Removed \(approved.count-failed) of \(approved.count) items.") }
            if failed > 0 { notes.append("Some items changed or could not be fully removed.") }
            for area in [CleanupArea.trash, .scratch] {
                do {
                    let (items, skipped) = try area.scan()
                    results += items.map { Entry(area:area,item:$0) }
                    if skipped > 0 { notes.append("Skipped \(skipped) protected or unreadable items.") }
                } catch { notes.append("\(area.title) unavailable. Check Privacy & Security in System Settings.") }
            }
            let output = results.sorted { $0.item.size > $1.item.size }
            let message = notes.joined(separator:" ")
            DispatchQueue.main.async {
                self.entries = output
                self.message = message
                self.busy = false
                self.scanned = true
            }
        }
    }
}
struct CleanupView: View {
    @ObservedObject var cleaner: Cleaner
    @LocalState private var confirm = false
    var body: some View {
        let chosen = cleaner.chosen
        let size = bytes(Double(chosen.reduce(0){ $0+$1.item.size }))
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:18) {
                Image(systemName:"trash.circle.fill").font(.system(size:48)).foregroundStyle(.secondary)
                VStack(alignment:.leading,spacing:5) {
                    Text("Review before deleting").font(.headline)
                    Text("Scans your local Trash and SysEye temporary files older than seven days. Leaves browser caches, project folders and cloud storage alone.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                Button(cleaner.scanned ? "Scan Again" : "Scan Files") { cleaner.scan() }.buttonStyle(.borderedProminent).controlSize(.large).disabled(cleaner.busy)
            }.padding(20).background(.thinMaterial,in:RoundedRectangle(cornerRadius:18))
            if !cleaner.message.isEmpty { Text(cleaner.message).foregroundStyle(.secondary) }
            if cleaner.busy {
                ProgressView("Checking files…").frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if cleaner.entries.isEmpty {
                ContentUnavailableView(cleaner.scanned ? "No eligible items" : "Ready to scan", systemImage:"checkmark.shield",
                    description:Text("Nothing is selected or deleted automatically."))
            } else {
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
            Divider()
            HStack {
                Text("\(chosen.count) selected  •  \(size)").foregroundStyle(.secondary)
                Spacer()
                Button("Delete Selected…",role:.destructive) { confirm = true }.disabled(chosen.isEmpty || cleaner.busy)
            }
        }.alert("Permanently delete \(chosen.count) selected items?",isPresented:$confirm) {
            Button("Cancel",role:.cancel) {}
            Button("Delete Permanently",role:.destructive) { cleaner.scan(removing:chosen) }
        } message: { Text("This will remove \(size), including the contents of selected folders. You can’t undo this.") }
    }
}
