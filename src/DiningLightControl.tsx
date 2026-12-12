import type { CSSProperties } from 'react';
import { Lightbulb } from 'lucide-react';
import { DINING_PENDANT, type LightingCommand } from './lighting-simulation';
import { usePopover } from './usePopover';
import './house-popovers.css';

import type { LightAnchor } from './viewer';

type Props = {
  anchor: LightAnchor;
  level: number;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  send: (command: LightingCommand) => void;
};

export function DiningLightControl({ anchor, level, open, onOpenChange, send }: Props) {
  const { panel } = usePopover(open, () => onOpenChange(false));
  const setLevel = (value: number) => send({ type: 'set-light-level', id: DINING_PENDANT, level: value });

  return <div className="dining-light-overlay" onKeyDown={event => {
    if (event.code === 'Space') event.stopPropagation();
  }}>
    <button type="button" className="dining-light-marker"
      style={{ left: anchor.x, top: anchor.y }} data-lit={level > 0}
      aria-label="Dining pendant" aria-expanded={open} aria-controls={open ? 'dining-light-card' : undefined}
      onClick={() => onOpenChange(!open)}>
      <Lightbulb size={17} aria-hidden="true"/>
    </button>
    {open && <section id="dining-light-card" ref={panel} className="house-popover dining-light-card" data-below={anchor.below}
      role="dialog" aria-labelledby="dining-light-title" tabIndex={-1}
      style={{ '--dining-light-x': `${anchor.x}px`, top: anchor.y } as CSSProperties}>
      <h2 id="dining-light-title">Dining pendant controls</h2>
      <div className="dining-light-row">
        <label className="dining-light-toggle">
          <span>Power</span>
          <input type="checkbox" role="switch" aria-label="Pendant power" checked={level > 0}
            onChange={event => setLevel(event.currentTarget.checked ? 82 : 0)}/>
        </label>
        <label>
          <span>Brightness <output>{level}%</output></span>
          <input type="range" aria-label="Pendant brightness" min={0} max={100} value={level}
            onChange={event => setLevel(event.currentTarget.valueAsNumber)}/>
        </label>
      </div>
    </section>}
  </div>;
}
