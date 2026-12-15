import Foundation

// Compile with SummaryDigest.swift, Backup.swift, Status.swift, Glass.swift, Owl.swift and Perch.swift.
@main
enum SummaryAndBackupTests {
    static func main() throws {
        let memory = """
        ## 要点
        - **测试通过**。
        - 只处理当前答复。

        ## 背景与约束
        已保留项目设置。
        ## 实施与验证
        已验证 3 项配置。
        ## 待办
        确认部署时间。
        """
        let digest = SummaryDigest(memory)
        precondition(digest.shortened && digest.points.count == 3)
        precondition(digest.points.first?.plain == "测试通过。")
        precondition(digest.points.last?.pending == true)
        precondition(digest.copyText.contains("确认部署时间"))
        precondition(!digest.copyText.contains("##") && !digest.copyText.contains("项目设置"))
        precondition(memory.contains("已验证 3 项配置。"))
        let older = SummaryDigest("- 一\n- 二\n- 三\n- 待办：四")
        precondition(older.points.map(\.plain) == ["一","二","待办：四"])
        let long = SummaryDigest("保留结论。" + String(repeating:"测试文本",count:30))
        precondition(long.shortened && long.points.first?.plain == "保留结论。")
        precondition(!SummaryDigest("简单结论。").shortened)
        precondition(SummaryDigest("   ").points.isEmpty)
        precondition(SummaryDigest(String(repeating:"无",count:80)).copyText.hasSuffix("…"))

        let decoder = JSONDecoder()
        let receipt = try decoder.decode(BackupSnapshot.self,from:Data("""
            {"createdAt":1797075432148,"bytes":1925120,"path":"/tmp/mock.db"}
            """.utf8))
        let old = BackupStatus(configured:true,lastSnapshotAt:1797075422000,snapshotCount:7,lastError:nil)
        let current = try decoder.decode(BackupStatus.self,from:Data("""
            {"configured":true,"lastSnapshotAt":1797075432181.5881,"snapshotCount":7,
             "lastSnapshotBytes":1925120,"lastError":null}
            """.utf8))
        let confirmed = BackupStatus.confirmed(receipt,status:current,previous:old.lastSnapshotAt)
        precondition(confirmed.snapshotCount == 7 && confirmed.lastSnapshotAt == current.lastSnapshotAt)
        let caption = BackupCaption(status:confirmed,phase:.success)
        precondition(caption.title.contains("本次备份") && caption.title.filter { $0 == ":" }.count == 2)
        precondition(caption.detail.contains("7 份") && !caption.warning)
        precondition(BackupCaption(status:confirmed,phase:.ready).title.contains("最近备份"))
        for status in [old,nil] {
            let fallback = BackupStatus.confirmed(receipt,status:status,previous:old.lastSnapshotAt)
            precondition(fallback.lastSnapshotAt == receipt.createdAt)
            precondition(fallback.lastSnapshotBytes == receipt.bytes)
        }
        let unknown = BackupStatus.confirmed(nil,status:old,previous:old.lastSnapshotAt)
        precondition(unknown.lastSnapshotAt == nil)
        precondition(BackupCaption(status:unknown,phase:.success).title == "已生成本地备份")
        precondition(BackupPhase.ready.canStart && BackupPhase.issue("测试").canStart)
        precondition(!BackupPhase.success.canStart && !BackupPhase.running.canStart)
        precondition(BackupCaption(status:old,phase:.issue("服务忙")).warning)
        print("PASS: Memory highlights, pending work, raw copy, backup time, retention, stale status and click guard.")
    }
}
