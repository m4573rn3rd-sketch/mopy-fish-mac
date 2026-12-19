import Foundation

/// A conditional transition from one animation clip to another inside `mopyfish.dat`.
struct MopyLink: Equatable {
    let targetClipID: Int
    /// Condition slots from `mopyfish.dat` (e.g. `"*"` = wildcard, `"0"`, `"1"`).
    let conditions: [String]
    let exitFrame: Int
    let entryFrame: Int
    /// Behavioral state delta vector from the matching `V` line (if present).
    let stateVector: [Int]

    func matches(feedActive: Bool, moodState: Int, leftClicked: Bool, rightClicked: Bool) -> Bool {
        // Columns in DATFILE.bin L lines (7 condition fields):
        // [0]: feed/hungry flag, [1]: sulk/angry, [2]: neutral, [3]: happy,
        // [4]: left-click/startle, [5]: interact/play, [6]: direction/priority
        func check(_ idx: Int, _ actual: Int) -> Bool {
            guard idx < conditions.count else { return true }
            let cond = conditions[idx]
            if cond == "*" || cond.isEmpty { return true }
            return Int(cond) == actual
        }

        if !check(0, feedActive ? 1 : 0) { return false }
        if !check(1, moodState == 0 ? 1 : 0) { return false }
        if !check(2, moodState == 1 ? 1 : 0) { return false }
        if !check(3, moodState == 2 ? 1 : 0) { return false }
        if !check(4, leftClicked ? 1 : 0) { return false }
        if !check(5, rightClicked ? 1 : 0) { return false }
        return true
    }
}

/// One animation clip definition parsed from `mopyfish.dat`.
struct MopyClip: Equatable, Identifiable {
    let id: Int
    let name: String
    let maxLoops: Int
    let minLoops: Int
    let frames: [Int]
    let links: [MopyLink]
}

/// Complete animation & transition graph parsed from `mopyfish.dat`.
struct MopyAnimationGraph {
    let clipsByID: [Int: MopyClip]
    let clipsByName: [String: MopyClip]

    var allClips: [MopyClip] {
        clipsByID.values.sorted { $0.id < $1.id }
    }

    /// Finds the next clip ID on the shortest valid bridge path from `sourceClipID` to `goalClipID`
    /// so the fish transitions smoothly through intermediate poses without teleporting.
    func nextClipOnShortestPath(from sourceClipID: Int, to goalClipID: Int) -> Int? {
        guard sourceClipID != goalClipID else { return nil }
        var queue: [(clipID: Int, firstStep: Int?)] = [(sourceClipID, nil)]
        var visited: Set<Int> = [sourceClipID]
        var head = 0

        while head < queue.count {
            let (curr, firstStep) = queue[head]
            head += 1
            guard let clip = clipsByID[curr] else { continue }
            for link in clip.links {
                let nextID = link.targetClipID
                guard clipsByID[nextID] != nil else { continue }
                let step = firstStep ?? nextID
                if nextID == goalClipID {
                    return step
                }
                if !visited.contains(nextID) {
                    visited.insert(nextID)
                    queue.append((nextID, step))
                }
            }
        }
        return nil
    }

    static func parse(contents: String) -> MopyAnimationGraph {
        let lines = contents
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }

        var clipsByID: [Int: MopyClip] = [:]
        var clipsByName: [String: MopyClip] = [:]

        var i = 0
        while i < lines.count {
            if lines[i] == "C", i + 4 < lines.count, let cid = Int(lines[i + 1]) {
                let name = lines[i + 2]
                let maxLoops = max(1, Int(lines[i + 3]) ?? 1)
                let minLoops = max(0, Int(lines[i + 4]) ?? 0)
                i += 5

                var frames: [Int] = []
                while i < lines.count && lines[i] != "E" {
                    if let f = Int(lines[i]) {
                        frames.append(f)
                    }
                    i += 1
                }
                if i < lines.count && lines[i] == "E" { i += 1 }

                var rawLinks: [[String]] = []
                if i < lines.count && lines[i] == "L" {
                    i += 1
                    while i < lines.count && lines[i] != "E" {
                        let line = lines[i]
                        if !line.isEmpty {
                            rawLinks.append(line.split(separator: ",", omittingEmptySubsequences: false).map {
                                $0.trimmingCharacters(in: .whitespaces)
                            })
                        }
                        i += 1
                    }
                    if i < lines.count && lines[i] == "E" { i += 1 }
                }

                var rawVecs: [[Int]] = []
                if i < lines.count && lines[i] == "V" {
                    i += 1
                    while i < lines.count && lines[i] != "E" {
                        let line = lines[i]
                        if !line.isEmpty {
                            let nums = line.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                            rawVecs.append(nums)
                        }
                        i += 1
                    }
                    if i < lines.count && lines[i] == "E" { i += 1 }
                }

                var links: [MopyLink] = []
                for (idx, parts) in rawLinks.enumerated() {
                    guard parts.count >= 10,
                          let targetID = Int(parts[0]),
                          let exitF = Int(parts[8]),
                          let entryF = Int(parts[9]) else {
                        continue
                    }
                    let conds = Array(parts[1...7])
                    let vec = idx < rawVecs.count ? rawVecs[idx] : []
                    links.append(MopyLink(
                        targetClipID: targetID,
                        conditions: conds,
                        exitFrame: exitF,
                        entryFrame: entryF,
                        stateVector: vec
                    ))
                }

                let clip = MopyClip(
                    id: cid,
                    name: name,
                    maxLoops: maxLoops,
                    minLoops: minLoops,
                    frames: frames,
                    links: links
                )
                clipsByID[cid] = clip
                clipsByName[name] = clip
            }
            i += 1
        }

        return MopyAnimationGraph(clipsByID: clipsByID, clipsByName: clipsByName)
    }
}

/// Parses sections from the original 1997 `INFO1` English manual.
enum MopyManualParser {
    struct Section: Identifiable, Equatable {
        let id: String
        let title: String
        let body: String
    }

    static func parse(_ raw: String) -> [Section] {
        let specs: [(tag: String, title: String)] = [
            ("OVERVIEW", "Your MOPy Fish"),
            ("FEEDING", "Feeding"),
            ("CARING", "Caring for Your Fish"),
            ("ACCESSORIES", "MOPy Points & Accessories"),
            ("GB", "How It Was Made (Global Beach)"),
            ("PRINTED", "Why MOPying? (1997 HP History)")
        ]

        var results: [Section] = []
        for (tag, title) in specs {
            let startToken = "<\(tag)>"
            guard let startRange = raw.range(of: startToken) else { continue }
            let tail = raw[startRange.upperBound...]
            guard let endRange = tail.range(of: "<END>") else { continue }
            var body = String(tail[..<endRange.lowerBound])
            body = body
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .replacingOccurrences(of: "<BR><BR>", with: "\n\n")
                .replacingOccurrences(of: "<BR>", with: "\n")
                .replacingOccurrences(of: #"I[0-9]\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty {
                results.append(Section(id: tag, title: title, body: body))
            }
        }
        return results
    }
}
