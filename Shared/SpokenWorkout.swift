import Foundation

/// Buổi tập theo cách người tập nói với Siri: "3 hiệp, mỗi hiệp 6 rep, mỗi rep 30 giây,
/// nghỉ giữa hiệp 10 giây". Trong câu nói, **hiệp/set là vòng ngoài** và rep là đoạn tập
/// trong một hiệp. `WorkoutConfig` đặt tên ngược lại (vòng ngoài là `reps`, đoạn tập
/// là `sets`), nên mọi chỗ chuyển đổi chỉ nằm ở `applied(to:)` và `spokenSummary`.
/// Giá trị nil = người dùng không nói, giữ cấu hình đã lưu.
struct SpokenWorkout: Equatable {
    var sets: Int?
    var repsPerSet: Int?
    var secondsPerRep: Int?
    var restBetweenSets: Int?
    var restBetweenReps: Int?
    var getReady: Int?

    var isEmpty: Bool { self == SpokenWorkout() }

    /// Gộp hai nguồn; giá trị của `other` thắng khi cả hai cùng có.
    func merging(_ other: SpokenWorkout) -> SpokenWorkout {
        SpokenWorkout(sets: other.sets ?? sets,
                      repsPerSet: other.repsPerSet ?? repsPerSet,
                      secondsPerRep: other.secondsPerRep ?? secondsPerRep,
                      restBetweenSets: other.restBetweenSets ?? restBetweenSets,
                      restBetweenReps: other.restBetweenReps ?? restBetweenReps,
                      getReady: other.getReady ?? getReady)
    }

    func applied(to saved: WorkoutConfig) -> WorkoutConfig {
        var c = saved
        if let sets { c.reps = sets }
        if let repsPerSet { c.sets = repsPerSet }
        if let secondsPerRep { c.work = secondsPerRep }
        if let restBetweenSets { c.restRep = restBetweenSets }
        if let restBetweenReps { c.restSet = restBetweenReps }
        if let getReady { c.prep = getReady }
        return c.normalized
    }
}

extension WorkoutConfig {
    /// Câu Siri đọc lại sau khi bắt đầu, dùng đúng cách gọi trong câu nói
    /// (hiệp = vòng ngoài), để người tập nghe là biết app hiểu đúng hay không.
    var spokenSummary: String {
        let c = normalized
        let sets = c.reps == 1 ? "1 set" : "\(c.reps) sets"
        let reps = c.sets == 1 ? "1 rep" : "\(c.sets) reps"
        var parts = ["\(sets) of \(reps), \(c.work)s each"]
        if c.sets > 1 { parts.append(c.restSet > 0 ? "\(c.restSet)s rest between reps" : "no rest between reps") }
        if c.reps > 1 { parts.append(c.restRep > 0 ? "\(c.restRep)s rest between sets" : "no rest between sets") }
        if c.prep > 0 { parts.append("\(c.prep)s to get ready") }
        return parts.joined(separator: ", ") + ". Total \(workoutTime(c.phases.last?.end ?? 0))."
    }
}

// MARK: - Đọc câu nói

extension SpokenWorkout {
    /// Đọc câu đọc chính tả của Siri (tiếng Việt hoặc tiếng Anh). Chỉ nhận số đứng ngay
    /// trước đơn vị (hiệp/set, rep, giây/phút): số lẻ loi bị bỏ qua thay vì đoán.
    /// Dấu phẩy và "và/and" tách mệnh đề, giúp gán đúng "nghỉ"/"mỗi rep" cho từng số.
    init(parsing text: String) {
        self.init()
        let tokens = SpokenTokenizer.tokens(in: text)
        let hits = SpokenTokenizer.hits(in: tokens)
        var unlabeled: [Int] = []

        for (index, hit) in hits.enumerated() {
            switch hit.unit {
            case .outer: sets = sets ?? hit.value
            case .inner: repsPerSet = repsPerSet ?? hit.value
            case .seconds, .minutes:   // `hits` đã đổi phút ra giây
                let seconds = hit.value
                let before = SpokenTokenizer.words(in: tokens, from: index == 0 ? 0 : hits[index - 1].end,
                                                   to: hit.start, keepingLastClause: true)
                let next = index + 1 < hits.count ? hits[index + 1].start : tokens.count
                let after = SpokenTokenizer.words(in: tokens, from: hit.end, to: next, keepingLastClause: false)
                // Tiếng Việt đặt nhãn trước số: từ đứng giữa hai số trong cùng mệnh đề
                // ("45 giây nghỉ 15 giây") thuộc về số sau.
                let sharesClause = next < tokens.count && !tokens[hit.end..<next].contains(.clause)
                switch Self.label(before: before, after: after, vietnamese: hit.vietnamese,
                                  afterBelongsToNext: sharesClause) {
                case .work: secondsPerRep = secondsPerRep ?? seconds
                case .restSets: restBetweenSets = restBetweenSets ?? seconds
                case .restReps: restBetweenReps = restBetweenReps ?? seconds
                case .prep: getReady = getReady ?? seconds
                case nil: unlabeled.append(seconds)
                }
            }
        }
        // "3 hiệp 6 rep 30 giây nghỉ 10 giây": thời lượng không nhãn lấp chỗ trống theo
        // thứ tự tự nhiên của câu: trước là thời gian mỗi rep, sau là nghỉ giữa hiệp.
        for seconds in unlabeled {
            if secondsPerRep == nil { secondsPerRep = seconds }
            else if restBetweenSets == nil { restBetweenSets = seconds }
        }
    }

    private enum Label { case work, restSets, restReps, prep }

    private static let restWords: Set = ["nghi", "rest", "break", "recover", "recovery", "pause"]
    private static let prepWords: Set = ["chuan", "khoi", "ready", "prep", "prepare", "warmup", "warm", "countdown"]
    private static let workWords: Set = ["rep", "reps", "lan", "luot", "moi", "each", "per", "work", "working", "tap", "on"]
    private static let setWords: Set = ["hiep", "set", "sets", "round", "rounds", "vong"]
    private static let repWords: Set = ["rep", "reps", "lan", "luot"]
    /// Từ mở đầu phần bổ nghĩa đứng sau số: "10 giây giữa các rep", "10 seconds between reps".
    private static let qualifierStarts: Set = ["giua", "between", "after", "sau"]
    /// Tiếng Anh hay đặt nhãn ngay trước số: "work 30 seconds, rest 10 seconds".
    private static let leadingEnglish: Set = ["rest", "break", "recover", "work", "prep", "ready", "warmup", "countdown"]

    private static func label(before: [String], after: [String], vietnamese: Bool,
                              afterBelongsToNext: Bool) -> Label? {
        let afterQualifier = after.first.map(qualifierStarts.contains) == true ? after : []
        if vietnamese {
            // Tiếng Việt đặt nhãn trước số ("mỗi rep 30 giây", "nghỉ giữa hiệp 10 giây").
            if let found = classify(before, qualifier: before + afterQualifier) { return found }
            if afterBelongsToNext { return afterQualifier.isEmpty ? nil : classify(after, qualifier: after) }
            return classify(after, qualifier: after)
        }
        if let last = before.last, leadingEnglish.contains(last),
           let found = classify([last], qualifier: before + afterQualifier) { return found }
        if let found = classify(after, qualifier: after) { return found }
        return classify(before, qualifier: before + afterQualifier)
    }

    private static func classify(_ words: [String], qualifier: [String]) -> Label? {
        if words.contains(where: restWords.contains) {
            // "nghỉ giữa hiệp" → vòng ngoài; "nghỉ giữa các rep" → giữa các rep trong hiệp.
            if let i = qualifier.firstIndex(where: { setWords.contains($0) || repWords.contains($0) }) {
                return repWords.contains(qualifier[i]) ? .restReps : .restSets
            }
            return .restSets
        }
        if words.contains(where: prepWords.contains) { return .prep }
        if words.contains(where: workWords.contains) { return .work }
        return nil
    }
}

/// Tách câu thành từ không dấu, số và ranh giới mệnh đề.
enum SpokenTokenizer {
    enum Token: Equatable {
        case word(String)
        case number(Double)
        case clause
    }

    enum Unit { case outer, inner, seconds, minutes }

    struct Hit {
        let value: Int
        let unit: Unit
        let vietnamese: Bool
        /// Vị trí token số và token ngay sau đơn vị.
        let start: Int
        let end: Int
    }

    private static let units: [String: Unit] = [
        "hiep": .outer, "set": .outer, "sets": .outer, "round": .outer, "rounds": .outer, "vong": .outer,
        "rep": .inner, "reps": .inner, "lan": .inner, "luot": .inner,
        "giay": .seconds, "s": .seconds, "sec": .seconds, "secs": .seconds,
        "second": .seconds, "seconds": .seconds,
        "phut": .minutes, "min": .minutes, "mins": .minutes, "minute": .minutes, "minutes": .minutes,
    ]
    private static let vietnameseUnits: Set = ["hiep", "vong", "lan", "luot", "giay", "phut"]

    /// Chữ số đọc thành chữ, chỉ được tính khi đứng ngay trước đơn vị
    /// ("sáu rep" là 6, còn "sau mỗi rep" vẫn là "sau").
    private static let numberWords: [String: Double] = [
        "mot": 1, "hai": 2, "ba": 3, "bon": 4, "tu": 4, "nam": 5, "sau": 6, "bay": 7,
        "tam": 8, "chin": 9, "muoi": 10,
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
        "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20,
        "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "a": 1, "an": 1,
    ]
    /// Số đọc bằng chữ ngay trước đơn vị, tối đa 3 từ: "ba mươi" 30, "bốn mươi lăm" 45,
    /// "mười lăm" 15, "forty five" 45. Trả về giá trị và vị trí từ đầu tiên.
    private static func spelledNumber(endingAt end: Int, in tokens: [Token]) -> (Double, Int)? {
        var words: [String] = []
        var first = end
        while first >= 0, end - first < 3, case .word(let w) = tokens[first],
              numberWords[w] != nil || w == "lam" || w == "nhan" {
            words.insert(w, at: 0)
            first -= 1
        }
        first += 1
        // "lăm"/"nhăm" chỉ là số khi đứng sau "mươi".
        while let w = words.first, w == "lam" || w == "nhan" || (w == "a" || w == "an") && words.count > 1 {
            words.removeFirst(); first += 1
        }
        guard !words.isEmpty else { return nil }
        // "nghỉ sau hiệp 20 giây": "sau" là "sau đó", không phải số 6.
        if first > 0, case .word(let previous) = tokens[first - 1], ["nghi", "giua"].contains(previous) {
            return nil
        }
        if let tensIndex = words.firstIndex(of: "muoi") {
            let tens = tensIndex > 0 ? numberWords[words[tensIndex - 1]] ?? 1 : 1
            if tensIndex > 1 { first += tensIndex - 1 }   // bỏ từ thừa phía trước
            let onesWord = tensIndex + 1 < words.count ? words[tensIndex + 1] : nil
            let ones: Double = switch onesWord {
            case nil: 0
            case "lam", "nhan": 5
            case "mot": 1
            case let w?: numberWords[w] ?? 0
            }
            return (tens * 10 + ones, first)
        }
        if words.contains(where: { w in w == "lam" || w == "nhan" }) { return nil }
        // Tiếng Anh: hàng chục + hàng đơn vị ("forty five"); tiếng Việt không có "mươi"
        // thì chỉ lấy từ cuối.
        let values = words.compactMap { numberWords[$0] }
        if values.count == 2, values[0] >= 20, values[0].truncatingRemainder(dividingBy: 10) == 0, values[1] < 10 {
            return (values[0] + values[1], end - 1)
        }
        return (values.last!, end)
    }

    private static let clauseWords: Set = ["va", "and", "then", "roi"]

    static func tokens(in text: String) -> [Token] {
        let folded = text.lowercased()
            .replacingOccurrences(of: "đ", with: "d")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var tokens: [Token] = []
        var word = ""
        var number = ""
        func flush() {
            if !number.isEmpty, let value = Double(number) { tokens.append(.number(value)) }
            if !word.isEmpty { tokens.append(clauseWords.contains(word) ? .clause : .word(word)) }
            number = ""; word = ""
        }
        let chars = Array(folded)
        for (i, ch) in chars.enumerated() {
            if ch.isASCII, ch.isNumber {
                if !word.isEmpty { flush() }
                number.append(ch)
            } else if (ch == "." || ch == ","), !number.isEmpty,
                      i + 1 < chars.count, chars[i + 1].isASCII, chars[i + 1].isNumber {
                number.append(".")   // "1,5 phút" / "1.5 minutes"
            } else if ch.isLetter {
                if !number.isEmpty { flush() }
                word.append(ch)
            } else {
                flush()
                if ",;.!?:\n".contains(ch) { tokens.append(.clause) }
            }
        }
        flush()
        return tokens
    }

    static func hits(in tokens: [Token]) -> [Hit] {
        var result: [Hit] = []
        for i in tokens.indices.dropLast() {
            guard case .word(let unitWord) = tokens[i + 1], let unit = units[unitWord] else { continue }
            let value: Double
            var start = i
            if case .number(let v) = tokens[i] {
                value = v
            } else if let (v, first) = spelledNumber(endingAt: i, in: tokens) {
                value = v; start = first
            } else { continue }
            // Phút đổi ra giây ngay ("1,5 phút" = 90 giây); số đếm và giây làm tròn.
            let amount = Int((unit == .minutes ? value * 60 : value).rounded())
            guard amount > 0 else { continue }
            result.append(Hit(value: amount, unit: unit == .minutes ? .seconds : unit,
                              vietnamese: vietnameseUnits.contains(unitWord),
                              start: start, end: i + 2))
        }
        return result
    }

    /// Các từ trong [from, to). `keepingLastClause`: chỉ lấy mệnh đề cuối (ngữ cảnh đứng
    /// trước số); ngược lại chỉ lấy mệnh đề đầu (ngữ cảnh đứng sau số).
    static func words(in tokens: [Token], from: Int, to: Int, keepingLastClause: Bool) -> [String] {
        guard from < to else { return [] }
        var clauses: [[String]] = [[]]
        for token in tokens[from..<to] {
            switch token {
            case .clause: clauses.append([])
            case .word(let w): clauses[clauses.count - 1].append(w)
            case .number: break
            }
        }
        return (keepingLastClause ? clauses.last : clauses.first) ?? []
    }
}
