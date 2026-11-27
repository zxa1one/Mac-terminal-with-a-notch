// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

struct NotchSwipe {
    enum Direction: Int {
        case left = -1
        case right = 1
    }

    enum Result {
        case pass, consume, move(Direction)
    }

    private enum Axis {
        case horizontal, vertical
    }

    private var axis: Axis?
    private var horizontal: CGFloat = 0
    private var vertical: CGFloat = 0
    private var reachedThreshold = false

    mutating func update(horizontal dx: CGFloat, vertical dy: CGFloat, phase: NSEvent.Phase) -> Result {
        if phase == .ended || phase == .cancelled {
            let result: Result = axis == .horizontal ? .consume : .pass
            self = NotchSwipe()
            return result
        }
        if phase == .began { self = NotchSwipe() }
        guard phase == .began || phase == .changed, axis != .vertical else { return .pass }
        guard !reachedThreshold else { return .consume }

        horizontal += dx
        vertical += abs(dy)
        if axis == nil {
            if vertical >= 8, vertical >= abs(horizontal) {
                axis = .vertical
                return .pass
            }
            guard abs(horizontal) >= 8, abs(horizontal) > vertical * 1.35 else { return .pass }
            axis = .horizontal
        }

        guard abs(horizontal) >= 32 else { return .consume }
        reachedThreshold = true
        return .move(horizontal < 0 ? .left : .right)
    }
}
