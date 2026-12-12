import { Keyboard, X } from 'lucide-react';
import { usePopover } from './usePopover';
import './house-popovers.css';

export function HouseHelp({ onClose }: { onClose: () => void }) {
  const { panel, close } = usePopover(true, onClose);

  return <section id="house-help" ref={panel} role="dialog" aria-labelledby="house-help-title" tabIndex={-1}
    className="house-popover house-help">
    <header className="house-popover-header">
      <Keyboard size={17} aria-hidden="true"/>
      <h2 id="house-help-title">House controls</h2>
      <button type="button" className="house-popover-close" onClick={close} aria-label="Close house controls">
        <X size={14} aria-hidden="true"/>
      </button>
    </header>
    <dl className="house-shortcuts">
      <dt>Pan</dt><dd><kbd>Space</kbd> + drag, or right-drag</dd>
      <dt>Orbit or tilt</dt><dd>Drag, or middle-drag</dd>
      <dt>Zoom</dt><dd>Scroll toward the pointer</dd>
      <dt>Move</dt><dd><kbd>WASD</kbd> or arrow keys</dd>
      <dt>Rotate</dt><dd><kbd>Q</kbd> or <kbd>E</kbd></dd>
      <dt>Fit view</dt><dd><kbd>F</kbd></dd>
      <dt>Isolate a room</dt><dd>Double-click the room</dd>
      <dt>Switch a light</dt><dd>Click its fixture in the 3D scene</dd>
      <dt>Entire home</dt><dd><kbd>Esc</kbd></dd>
      <dt>Scene display</dt><dd>Right-click or <kbd>Shift</kbd> + <kbd>F10</kbd></dd>
    </dl>
    <p>Hold Shift to move faster. In Floor Plan, drag to pan.</p>
    <p>On a touchscreen, drag to orbit. Use two fingers to pan or zoom.</p>
    <p>Click a piece of furniture to select it and use the inspector to adjust its position.</p>
    <small>Verify dimensions before using the model as a construction reference.</small>
  </section>;
}
