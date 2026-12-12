import type { EchoRoom } from './media-simulation';

type Speaker = { id: string; name: string };
export type ConnectDevice = Speaker & { available: boolean };
export type SpotifyTrack = { id: string; name: string; artist: string };
export type SpotifyStatus = { clientID: string; draftID?: string; speakers: Partial<Record<EchoRoom, Speaker>> };
export const emptySpotifyStatus: SpotifyStatus = { clientID: '', speakers: {} };

type SpotifyAction =
  | { action: 'status' | 'disconnect' | 'devices' | 'dashboard' | 'dictate' }
  | { action: 'openSpotify'; track?: string }
  | { action: 'connect'; clientID: string }
  | { action: 'bind'; room: EchoRoom; id: string }
  | { action: 'search'; query: string }
  | { action: 'play'; room: EchoRoom; track: string }
  | { action: 'pause'; room: EchoRoom };

type SpotifyWindow = Window & { webkit?: { messageHandlers?: {
  spotify?: { postMessage(message: SpotifyAction): Promise<unknown> };
} } };

export function spotifyBridge() {
  return (window as SpotifyWindow).webkit?.messageHandlers?.spotify;
}

export async function requestSpotify<T>(message: SpotifyAction): Promise<T> {
  const bridge = spotifyBridge();
  if (!bridge) throw new Error('Abra o app para Mac para usar o Spotify Connect.');
  return await bridge.postMessage(message) as T;
}
