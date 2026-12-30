/// The food search, built once, when first asked for. Reading the table and searching it are done
/// away from the main thread.
@MainActor public final class FoodLibrary {
  private let table: @Sendable () throws -> FoodTable
  private var loading: Task<FoodSearch?, Never>?

  public init(table: @escaping @Sendable () throws -> FoodTable = { try FoodTable.bundled() }) {
    self.table = table
  }

  /// Nil when the table cannot be read.
  public func matches(_ text: String) async -> [Food]? {
    guard let search = await built() else { return nil }
    return await Self.matches(text, in: search)
  }

  /// Nil when the table cannot be read.
  public func count() async -> Int? {
    await built()?.count
  }

  private func built() async -> FoodSearch? {
    let search =
      loading
      ?? Task.detached(priority: .userInitiated) { [table] in
        (try? table()).map { FoodSearch(foods: $0.foods) }
      }
    loading = search
    return await search.value
  }

  @concurrent private static func matches(_ text: String, in search: FoodSearch) async -> [Food] {
    search.matches(text)
  }
}
