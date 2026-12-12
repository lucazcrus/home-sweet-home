import { useEffect, useRef } from 'react';

export function usePopover(open: boolean, onDismiss: () => void) {
  const panel = useRef<HTMLElement>(null);
  const dismiss = useRef(onDismiss);
  const previousFocus = useRef<HTMLElement | null>(null);
  dismiss.current = onDismiss;

  function close() {
    const element = panel.current;
    const trigger = element?.ownerDocument.querySelector<HTMLElement>(`[aria-controls="${element.id}"]`);
    const focus = trigger ?? previousFocus.current;
    dismiss.current();
    if (focus?.isConnected) focus.focus({ preventScroll: true });
  }

  useEffect(() => {
    const element = panel.current;
    if (!open || !element) return;
    const doc = element.ownerDocument;
    const trigger = doc.querySelector<HTMLElement>(`[aria-controls="${element.id}"]`);
    if (doc.activeElement instanceof HTMLElement && !element.contains(doc.activeElement)) {
      previousFocus.current = doc.activeElement;
    }
    element.focus({ preventScroll: true });

    const pointerDown = (event: PointerEvent) => {
      if (event.target instanceof Node && !element.contains(event.target) && !trigger?.contains(event.target)) {
        dismiss.current();
      }
    };
    const keyDown = (event: KeyboardEvent) => {
      if (event.key !== 'Escape' || event.defaultPrevented) return;
      event.preventDefault();
      event.stopPropagation();
      close();
    };
    doc.addEventListener('pointerdown', pointerDown, true);
    doc.addEventListener('keydown', keyDown, true);
    return () => {
      doc.removeEventListener('pointerdown', pointerDown, true);
      doc.removeEventListener('keydown', keyDown, true);
    };
  }, [open]);

  return { panel, close };
}
