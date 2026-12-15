import Foundation
import SwiftUI

// Compile with Usage.swift, Glass.swift, Owl.swift, Status.swift and Perch.swift.
@main
enum UsageTests {
    static func main() throws {
        let catalog = ["gpt-6.3-astra","gpt-6.2-astra","gpt-6-astra",
                       "gpt-6.2-sol","gpt-6.1-sol","gpt-6-sol",
                       "gpt-6.1-terra","gpt-6-luna","gpt-5.6-luna"]
        let marks = catalog.map(ModelMark.init)
        precondition(Set(marks.map(\.title)).count == catalog.count)
        precondition(Set(marks.map(\.tint)).count == catalog.count)
        precondition(marks[0].title == "6.3 Astra" && marks[3].title == "6.2 Sol")
        precondition(marks[0].symbol != marks[3].symbol)
        let custom = "vendor/my-v1.2"
        precondition(ModelMark(custom).title == custom)
        let data = Data("""
            {"today":[{"model":"gpt-6.3-astra","provider":"codex","count":1,"missing":0,
                       "total":6981,"input":6969,"output":12,"cached":6016},
                      {"model":"gpt-6.3-astra","provider":"api","count":1,"missing":1,"total":null}],
             "all":[]}
            """.utf8)
        let report = try JSONDecoder().decode(UsageReport.self,from:data)
        let totals = UsageTotals(report.today)
        precondition(totals.count == 2 && totals.missing == 1 && totals.total == 6981)
        precondition(report.today[0].id != report.today[1].id)
        precondition(UsageTotals([report.today[1]]).total == nil)
        precondition(UsageTotals([]).total == 0)
        precondition(tokenText(nil) != tokenText(0))
        print("PASS: distinct model labels, provider IDs and partial usage totals.")
    }
}
