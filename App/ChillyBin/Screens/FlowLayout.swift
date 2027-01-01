import SwiftUI

/// Its views side by side, going on to a further line where one is full. A view wider than a line
/// is offered the line's width, so that its words wrap.
struct FlowLayout: Layout {
  var spacing: CGFloat = 10

  private struct Line {
    var views: [(index: Int, size: CGSize)] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity
    let lines = arranged(subviews, within: width)
    let gaps = spacing * CGFloat(max(lines.count - 1, 0))
    return CGSize(
      width: width.isFinite ? width : lines.map(\.width).max() ?? 0,
      height: lines.map(\.height).reduce(gaps, +))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var top = bounds.minY
    for line in arranged(subviews, within: bounds.width) {
      var left = bounds.minX
      for (index, size) in line.views {
        // Centred on its line, as a word beside a button is.
        subviews[index].place(
          at: CGPoint(x: left, y: top + line.height / 2), anchor: .leading,
          proposal: ProposedViewSize(size))
        left += size.width + spacing
      }
      top += line.height + spacing
    }
  }

  private func arranged(_ subviews: Subviews, within width: CGFloat) -> [Line] {
    var lines: [Line] = []
    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
      if let last = lines.last, last.width + spacing + size.width <= width {
        lines[lines.count - 1].width += spacing + size.width
        lines[lines.count - 1].height = max(last.height, size.height)
        lines[lines.count - 1].views.append((index, size))
      } else {
        lines.append(Line(views: [(index, size)], width: size.width, height: size.height))
      }
    }
    return lines
  }
}
