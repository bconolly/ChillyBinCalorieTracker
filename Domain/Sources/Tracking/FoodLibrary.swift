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
    let search =
      loading
      ?? Task.detached(priority: .userInitiated) { [table] in
        (try? table()).map { FoodSearch(foods: $0.foods) }
      }
    loading = search
    guard let search = await search.value else { return nil }
    return await Self.matches(text, in: search)
  }

  @concurrent private static func matches(_ text: String, in search: FoodSearch) async -> [Food] {
    search.matches(text)
  }
}
