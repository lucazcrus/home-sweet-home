import { useEffect, useLayoutEffect, useRef, type KeyboardEvent } from 'react';
import { createPortal } from 'react-dom';
import { Check } from 'lucide-react';
import './scene-context-menu.css';

export type SceneMenuAction = 'walls' | 'cutWalls' | 'roof' | 'floor' | 'site' | 'editor';
export type SceneMenuOption = {
  action: SceneMenuAction;
  title: string;
  checked?: boolean;
  disabled?: boolean;
};
export type SceneMenuPoint = { x: number; y: number };

type SceneMenuBridge = {
  postMessage(payload: SceneMenuPoint & { options: readonly SceneMenuOption[] }): Promise<SceneMenuAction | null>;
};

export function requestNativeSceneMenu(point: SceneMenuPoint, options: readonly SceneMenuOption[]) {
  const bridge = (window as Window & { webkit?: { messageHandlers?: { sceneMenu?: SceneMenuBridge } } })
    .webkit?.messageHandlers?.sceneMenu;
  return bridge?.postMessage({ ...point, options });
}

type SceneMenuProps = {
  point: SceneMenuPoint;
  options: readonly SceneMenuOption[];
  onChoose(action: SceneMenuAction): void;
  onDismiss(): void;
};

export function SceneContextMenu({ point, options, onChoose, onDismiss }: SceneMenuProps) {
  const menu = useRef<HTMLDivElement>(null);

  useLayoutEffect(() => {
    const element = menu.current!;
    const previousFocus = document.activeElement;
    const margin = 8;
    const { width, height } = element.getBoundingClientRect();
    element.style.left = `${Math.max(margin, Math.min(point.x, window.innerWidth - width - margin))}px`;
    element.style.top = `${Math.max(margin, Math.min(point.y, window.innerHeight - height - margin))}px`;
    const firstOption = element.querySelector<HTMLButtonElement>('button:not(:disabled)');
    (firstOption ?? element).focus({ preventScroll: true });
    return () => {
      if (document.activeElement !== document.body && !element.contains(document.activeElement)) return;
      if (previousFocus instanceof HTMLElement && previousFocus.isConnected) previousFocus.focus({ preventScroll: true });
    };
  }, [point]);

  useEffect(() => {
    const dismissOutside = (event: PointerEvent) => {
      if (event.target instanceof Node && !menu.current?.contains(event.target)) onDismiss();
    };
    document.addEventListener('pointerdown', dismissOutside, true);
    window.addEventListener('blur', onDismiss);
    window.addEventListener('resize', onDismiss);
    return () => {
      document.removeEventListener('pointerdown', dismissOutside, true);
      window.removeEventListener('blur', onDismiss);
      window.removeEventListener('resize', onDismiss);
    };
  }, [onDismiss]);

  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    event.stopPropagation();
    if (event.key === 'Escape' || event.key === 'Tab') {
      event.preventDefault();
      onDismiss();
      return;
    }
    const key = event.key;
    if (key !== 'ArrowUp' && key !== 'ArrowDown' && key !== 'Home' && key !== 'End') return;
    event.preventDefault();
    const buttons = Array.from(event.currentTarget.querySelectorAll<HTMLButtonElement>('button:not(:disabled)'));
    if (!buttons.length) return;
    const current = buttons.findIndex(button => button === document.activeElement);
    let next = 0;
    if (key === 'End') next = buttons.length - 1;
    if (key === 'ArrowDown') next = (current + 1) % buttons.length;
    if (key === 'ArrowUp') next = current <= 0 ? buttons.length - 1 : current - 1;
    buttons[next].focus();
  };

  return createPortal(
    <div ref={menu} className="scene-context-menu" role="menu" aria-label="Scene display" tabIndex={-1}
      onContextMenu={event => event.preventDefault()} onKeyDown={onKeyDown}>
      {options.filter(option => !option.disabled).map(({ action, title, checked }) =>
        <button key={action} type="button" role={checked === undefined ? 'menuitem' : 'menuitemcheckbox'}
          aria-checked={checked}
          tabIndex={-1} onClick={() => onChoose(action)}>
          <span aria-hidden="true">{checked && <Check size={14}/>}</span>
          {title}
        </button>,
      )}
    </div>,
    document.body,
  );
}
