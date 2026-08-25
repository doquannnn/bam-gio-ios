import Foundation

/// Mô hình buổi tập — thuần, không UI, không đồng hồ thực.
///
/// Cấu trúc lồng nhau:
///   chuẩn bị → rep { hiệp → nghỉ hiệp … } → nghỉ rep → rep tiếp theo
///
/// QUY ƯỚC: mọi mốc thời gian ở đây là MILI GIÂY. Cài đặt của người dùng nhập
/// theo giây, việc quy đổi xảy ra đúng một lần trong `Schedule.build`.

/// Các loại pha trong một buổi tập.
public enum PhaseKind: String, Codable, Sendable, CaseIterable {
    case prep
    case work
    case restSet
    case restRep
}

/// Một pha đã được đặt đúng vị trí trên trục thời gian.
public struct Phase: Equatable, Sendable {
    public let kind: PhaseKind
    public let rep: Int
    public let set: Int
    public let durMs: Int
    public let startMs: Int
    public let endMs: Int
}

/// Cài đặt buổi tập. Đơn vị giây, trừ `reps`/`sets` là số đếm.
///
/// Bộ khởi tạo LUÔN kẹp về biên hợp lệ và lấy mặc định cho giá trị nil, nên
/// một `Config` dựng ra thì đã sạch. (Bên JS việc này nằm ở `sanitizeConfig`;
/// ở đây kiểu dữ liệu gánh luôn, khỏi quên gọi.)
public struct Config: Equatable, Codable, Sendable {
    public var reps: Int
    public var sets: Int
    public var work: Int
    public var restSet: Int
    public var restRep: Int
    public var prep: Int

    /// Cài đặt mặc định.
    public static let defaults = Config()

    /// Biên hợp lệ của từng cài đặt.
    public enum Limits {
        public static let reps = 1...99
        public static let sets = 1...99
        public static let work = 1...3599
        public static let restSet = 0...3599
        public static let restRep = 0...3599
        public static let prep = 0...300
    }

    /// nil ⇒ lấy mặc định. Ngoài biên ⇒ kẹp lại. Không bao giờ ném lỗi.
    public init(
        reps: Int? = nil,
        sets: Int? = nil,
        work: Int? = nil,
        restSet: Int? = nil,
        restRep: Int? = nil,
        prep: Int? = nil
    ) {
        self.reps = clamp(reps ?? 3, Limits.reps.lowerBound, Limits.reps.upperBound)
        self.sets = clamp(sets ?? 4, Limits.sets.lowerBound, Limits.sets.upperBound)
        self.work = clamp(work ?? 30, Limits.work.lowerBound, Limits.work.upperBound)
        self.restSet = clamp(restSet ?? 15, Limits.restSet.lowerBound, Limits.restSet.upperBound)
        self.restRep = clamp(restRep ?? 60, Limits.restRep.lowerBound, Limits.restRep.upperBound)
        self.prep = clamp(prep ?? 10, Limits.prep.lowerBound, Limits.prep.upperBound)
    }

    /// Kẹp lại về biên. Cần vì các thuộc tính là `var` — màn hình cài đặt sửa
    /// trực tiếp được, nên trước khi dựng lịch phải chuẩn hoá thêm một lần.
    public func sanitized() -> Config {
        Config(reps: reps, sets: sets, work: work, restSet: restSet, restRep: restRep, prep: prep)
    }

    /// Đọc từ kho lưu: khoá thiếu hoặc sai kiểu thì lùi về mặc định, không ném lỗi.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            reps: try? c.decodeIfPresent(Int.self, forKey: .reps),
            sets: try? c.decodeIfPresent(Int.self, forKey: .sets),
            work: try? c.decodeIfPresent(Int.self, forKey: .work),
            restSet: try? c.decodeIfPresent(Int.self, forKey: .restSet),
            restRep: try? c.decodeIfPresent(Int.self, forKey: .restRep),
            prep: try? c.decodeIfPresent(Int.self, forKey: .prep)
        )
    }

    /// Tổng số hiệp trong buổi tập.
    public var totalSets: Int { reps * sets }

    /// Câu mô tả cấu trúc buổi tập hiện lên màn hình cài đặt.
    public var structureDescription: String {
        let restSetPart = (sets > 1 && restSet > 0) ? ", nghỉ \(restSet)s giữa các hiệp" : ""
        let restRepPart = (reps > 1 && restRep > 0)
            ? " Hết một rep nghỉ \(restRep)s rồi sang rep tiếp theo."
            : ""
        return "Mỗi rep gồm \(sets) hiệp × \(work)s\(restSetPart).\(restRepPart)"
    }
}

/// Danh sách pha theo thứ tự thời gian, kèm tổng thời lượng.
public struct Schedule: Equatable, Sendable {
    public let phases: [Phase]
    public let totalMs: Int
    public let cfg: Config?

    /// Lịch rỗng — trạng thái của engine trước khi `load`.
    public static let empty = Schedule(phases: [], totalMs: 0, cfg: nil)

    /// Dựng danh sách pha theo thứ tự thời gian.
    /// Pha có thời lượng 0 (vd. không nghỉ) bị bỏ hẳn, không tạo pha rỗng.
    public static func build(_ rawCfg: Config) -> Schedule {
        let cfg = rawCfg.sanitized()
        var phases: [Phase] = []
        var cursor = 0

        func push(_ kind: PhaseKind, _ seconds: Int, rep: Int, set: Int) {
            guard seconds > 0 else { return }
            let durMs = seconds * 1000
            phases.append(
                Phase(kind: kind, rep: rep, set: set,
                      durMs: durMs, startMs: cursor, endMs: cursor + durMs)
            )
            cursor += durMs
        }

        push(.prep, cfg.prep, rep: 1, set: 1)
        for r in 1...cfg.reps {
            for s in 1...cfg.sets {
                push(.work, cfg.work, rep: r, set: s)
                if s < cfg.sets { push(.restSet, cfg.restSet, rep: r, set: s) }
            }
            if r < cfg.reps { push(.restRep, cfg.restRep, rep: r, set: cfg.sets) }
        }

        return Schedule(phases: phases, totalMs: cursor, cfg: cfg)
    }

    /// Chỉ số pha đang chứa mốc `elapsedMs` (tìm nhị phân).
    /// Quá cuối buổi tập thì trả về pha cuối cùng; lịch rỗng trả -1.
    public func phaseIndex(at elapsedMs: Int) -> Int {
        guard !phases.isEmpty else { return -1 }
        let t = max(0, elapsedMs)
        if t >= totalMs { return phases.count - 1 }

        var lo = 0
        var hi = phases.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if t < phases[mid].endMs { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    /// Pha ở chỉ số `i`, nil nếu ngoài mảng.
    public func phase(at i: Int) -> Phase? {
        phases.indices.contains(i) ? phases[i] : nil
    }
}
