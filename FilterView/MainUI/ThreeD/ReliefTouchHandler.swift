//
//  ReliefTouchHandler.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/13/26.
//
//  Copyright 2026 Stuart Rankin
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

#if os(iOS)
import UIKit

/// Turns touches into movements of the 3D view. Drag with one finger to rotate and with two to move, pinch to zoom, and
/// double-tap to reset.
final class ReliefTouchHandler: NSObject, UIGestureRecognizerDelegate
{
    var OnGesture: (ReliefGesture) -> Void = { _ in }

    func Attach(to View: UIView)
    {
        let Orbit = UIPanGestureRecognizer(target: self, action: #selector(Orbited))
        Orbit.maximumNumberOfTouches = 1
        let Move = UIPanGestureRecognizer(target: self, action: #selector(Moved))
        Move.minimumNumberOfTouches = 2
        let Pinch = UIPinchGestureRecognizer(target: self, action: #selector(Pinched))
        let Tap = UITapGestureRecognizer(target: self, action: #selector(Tapped))
        Tap.numberOfTapsRequired = 2
        for Recognizer in [Orbit, Move, Pinch, Tap]
        {
            Recognizer.delegate = self
            View.addGestureRecognizer(Recognizer)
        }
    }

    /// Two fingers can move and pinch at once.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool
    {
        true
    }

    /// The distance dragged since the last call.
    private func Step(_ Recognizer: UIPanGestureRecognizer) -> (Right: Float, Down: Float)
    {
        let Moved = Recognizer.translation(in: Recognizer.view)
        Recognizer.setTranslation(.zero, in: Recognizer.view)
        return (Float(Moved.x), Float(Moved.y))
    }

    @objc private func Orbited(_ Recognizer: UIPanGestureRecognizer)
    {
        let Dragged = Step(Recognizer)
        OnGesture(.Orbit(Right: Dragged.Right, Down: Dragged.Down))
        Finish(Recognizer)
    }

    @objc private func Moved(_ Recognizer: UIPanGestureRecognizer)
    {
        let Dragged = Step(Recognizer)
        OnGesture(.Move(Right: Dragged.Right, Down: Dragged.Down))
        Finish(Recognizer)
    }

    @objc private func Pinched(_ Recognizer: UIPinchGestureRecognizer)
    {
        OnGesture(.Magnify(DistanceFactor: 1 / Float(max(Recognizer.scale, 0.01))))
        Recognizer.scale = 1
        Finish(Recognizer)
    }

    @objc private func Tapped(_ Recognizer: UITapGestureRecognizer)
    {
        OnGesture(.Reset)
    }

    private func Finish(_ Recognizer: UIGestureRecognizer)
    {
        if Recognizer.state == .ended || Recognizer.state == .cancelled
        {
            OnGesture(.Ended)
        }
    }
}
#endif
