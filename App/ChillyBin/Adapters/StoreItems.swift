import Foundation

extension FileManager {
  /// The folder and everything under it, as a file in a subfolder may not take the folder's
  /// protection.
  func folderAndItems(at folder: URL) throws -> [URL] {
    let under = try subpathsOfDirectory(atPath: folder.path(percentEncoded: false))
    return [folder] + under.map { folder.appending(path: $0) }
  }
}
