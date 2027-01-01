import Foundation

@main struct SafetyTests {
    static func main() throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent(".build/test-\(UUID())")
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:root) }
        let area = CleanupArea(root:root,temporary:false)
        let scratch = CleanupArea(root:root,temporary:true)
        func at(_ path:String) -> URL { root.appendingPathComponent(path) }
        func write(_ path:String) throws { try Data([0,1,2]).write(to:at(path)) }
        try fm.createDirectory(at:at("project/.git"),withIntermediateDirectories:true)
        try fm.createDirectory(at:at("reviewed"),withIntermediateDirectories:true)
        try write("reviewed/item")
        try write("protected.icloud")
        try write("excluded")
        try fm.createSymbolicLink(at:at("symlink"),withDestinationURL:at("excluded"))
        try write("SysEye-old.tmp")
        try write("SysEye-fresh.tmp")
        try fm.setAttributes([.modificationDate:Date(timeIntervalSinceNow:-86400*9)],ofItemAtPath:at("SysEye-old.tmp").path)
        let (eligible,skipped) = try area.scan()
        precondition(skipped == 3)
        let temp = try scratch.scan().0
        precondition(temp.map(\.name) == ["SysEye-old.tmp"])
        let folder = eligible.first { $0.name == "reviewed" }!
        precondition(folder.size == 3)
        try write("reviewed/added")
        do { try area.delete(folder); fatalError("Changed directory deleted") } catch CleanupError.changed {}
        precondition(fm.fileExists(atPath:at("reviewed/item").path))
        try area.delete(area.scan().0.first { $0.name == "reviewed" }!)
        precondition(!fm.fileExists(atPath:at("reviewed").path))
        try scratch.delete(temp[0])
        for path in ["SysEye-fresh.tmp","project/.git","excluded","symlink","protected.icloud"] {
            precondition(fm.fileExists(atPath:at(path).path))
        }
        print("Cleanup tests passed")
    }
}
