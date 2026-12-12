export const DINING_PENDANT = 'living.dining-pendant';
export type LightingPreset = 'day' | 'night' | 'dinner';
type AmbientMode = Exclude<LightingPreset, 'dinner'>;

export type LightingState = Readonly<{
  version: 1;
  preset: LightingPreset;
  ambientMode: AmbientMode;
  pendantLevel: number | null;
}>;

export type LightingCommand =
  | { type: 'apply-preset'; preset: LightingPreset }
  | { type: 'set-light-level'; id: typeof DINING_PENDANT; level: number };

export const initialLighting: LightingState = {
  version: 1,
  preset: 'day',
  ambientMode: 'day',
  pendantLevel: null,
};

export function updateLighting(state: LightingState, command: unknown): LightingState {
  if (!command || typeof command !== 'object' || !('type' in command)) return state;

  if (command.type === 'apply-preset' && 'preset' in command) {
    const { preset } = command;
    if (preset !== 'day' && preset !== 'night' && preset !== 'dinner') return state;
    if (preset === state.preset && state.pendantLevel === null) return state;
    const ambientMode = preset === 'dinner' ? state.ambientMode : preset;
    return { ...state, preset, ambientMode, pendantLevel: null };
  }

  if (command.type === 'set-light-level' && 'id' in command && command.id === DINING_PENDANT &&
      'level' in command && typeof command.level === 'number' && Number.isFinite(command.level)) {
    const level = Math.round(Math.min(100, Math.max(0, command.level)));
    return level === state.pendantLevel ? state : { ...state, pendantLevel: level };
  }
  return state;
}

export function lightingForRoom(state: LightingState, living: boolean) {
  const dinner = living && state.preset === 'dinner';
  const night = dinner || state.ambientMode === 'night';
  const level = state.pendantLevel ?? (dinner ? 82 : night ? 100 : 0);
  return { dinner, night, level };
}
