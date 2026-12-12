export const echoRooms = ['living', 'office', 'kitchen'] as const;
export type EchoRoom = typeof echoRooms[number];
export type MediaDevice = 'tv' | EchoRoom;
type EchoResponse = { startedAt: number; duration: number };
export type MediaState = { tvSince: number | null; echoes: Partial<Record<EchoRoom, EchoResponse>> };
export const echoDuration = 2300;
export const initialMedia: MediaState = { tvSince: null, echoes: {} };

export function activateMedia(state: MediaState, device: MediaDevice, now: number, duration = echoDuration): MediaState {
  if (device === 'tv') return { ...state, tvSince: state.tvSince === null ? now : null };
  return { ...state, echoes: { ...state.echoes, [device]: { startedAt: now, duration } } };
}

export function expireEchoes(state: MediaState, now: number): MediaState {
  const expired = echoRooms.filter(room => {
    const response = state.echoes[room];
    return response && now - response.startedAt >= response.duration;
  });
  if (!expired.length) return state;
  const echoes = { ...state.echoes };
  for (const room of expired) delete echoes[room];
  return { ...state, echoes };
}
