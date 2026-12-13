//
//  ReliefEventView.swift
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

#if os(macOS)
import AppKit

/// Turns mouse and trackpad events into movements of the 3D view. Drag to rotate; drag with Command, or with the right or middle
/// button, to move; turn the wheel or pinch to zoom; scroll with a trackpad to move; double-click to reset.
final class ReliefEventView: NSView
{
    var OnGesture: (ReliefGesture) -> Void = { _ in }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool
    {
        true
    }

    override func mouseDown(with event: NSEvent)
    {
        if event.clickCount == 2
        {
            OnGesture(.Reset)
        }
    }

    override func mouseDragged(with event: NSEvent)
    {
        if event.modifierFlags.contains(.command)
        {
            OnGesture(.Move(Right: Float(event.deltaX), Down: Float(event.deltaY)))
        }
        else
        {
            OnGesture(.Orbit(Right: Float(event.deltaX), Down: Float(event.deltaY)))
        }
    }

    override func rightMouseDragged(with event: NSEvent)
    {
        OnGesture(.Move(Right: Float(event.deltaX), Down: Float(event.deltaY)))
    }

    override func otherMouseDragged(with event: NSEvent)
    {
        rightMouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent)
    {
        OnGesture(.Ended)
    }

    override func rightMouseUp(with event: NSEvent)
    {
        OnGesture(.Ended)
    }

    override func otherMouseUp(with event: NSEvent)
    {
        OnGesture(.Ended)
    }

    override func scrollWheel(with event: NSEvent)
    {
        if event.hasPreciseScrollingDeltas
        {
            // A trackpad, or a mouse that scrolls like one.
            OnGesture(.Move(Right: Float(event.scrollingDeltaX), Down: Float(event.scrollingDeltaY)))
            if event.phase == .ended || event.momentumPhase == .ended
            {
                OnGesture(.Ended)
            }
        }
        else if event.scrollingDeltaY != 0
        {
            OnGesture(.Magnify(DistanceFactor: event.scrollingDeltaY > 0 ? 0.9 : 1.1))
        }
    }

    override func magnify(with event: NSEvent)
    {
        OnGesture(.Magnify(DistanceFactor: 1 / Float(max(1 + event.magnification, 0.01))))
        if event.phase == .ended
        {
            OnGesture(.Ended)
        }
    }
}
#endif
