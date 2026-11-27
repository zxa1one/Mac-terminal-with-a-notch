/*
 * Atoll (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
 *
 * Originally from boring.notch project
 * Modified and adapted for Atoll (DynamicIsland)
 * Adapted for Notch Terminal on 2026-11-27 with inward elliptical top
 * corners when expanded and without the Xcode preview.
 * See NOTICE for details.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import SwiftUI

struct NotchShape: Shape {
    // A positive inset rounds the top inward. A negative inset flares the closed notch.
    var topInset: CGFloat
    var topCornerHeight: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get {
            .init(.init(topInset, topCornerHeight), bottomCornerRadius)
        }
        set {
            topInset = newValue.first.first
            topCornerHeight = newValue.first.second
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let topLeft = rect.minX + max(0, topInset)
        let topRight = rect.maxX - max(0, topInset)
        let left = rect.minX - min(0, topInset)
        let right = rect.maxX + min(0, topInset)
        let topShoulder = rect.minY + topCornerHeight
        let bottomShoulder = rect.maxY - bottomCornerRadius
        // Cubic Bézier control point offsets for a quarter ellipse.
        let arcControl: CGFloat = 0.55228475
        let horizontalOffset = topInset * arcControl
        let verticalOffset = topCornerHeight * arcControl

        var path = Path()
        path.move(to: CGPoint(x: topLeft, y: rect.minY))

        path.addCurve(
            to: CGPoint(x: left, y: topShoulder),
            control1: CGPoint(x: topLeft - horizontalOffset, y: rect.minY),
            control2: CGPoint(x: left, y: topShoulder - verticalOffset)
        )

        path.addLine(to: CGPoint(x: left, y: bottomShoulder))
        path.addQuadCurve(
            to: CGPoint(x: left + bottomCornerRadius, y: rect.maxY),
            control: CGPoint(x: left, y: rect.maxY)
        )

        path.addLine(to: CGPoint(x: right - bottomCornerRadius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: right, y: bottomShoulder),
            control: CGPoint(x: right, y: rect.maxY)
        )

        path.addLine(to: CGPoint(x: right, y: topShoulder))
        path.addCurve(
            to: CGPoint(x: topRight, y: rect.minY),
            control1: CGPoint(x: right, y: topShoulder - verticalOffset),
            control2: CGPoint(x: topRight + horizontalOffset, y: rect.minY)
        )
        path.closeSubpath()

        return path
    }
}
