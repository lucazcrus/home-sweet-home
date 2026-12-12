import type { MediaDevice } from './media-simulation';

type Playback = { source: AudioBufferSourceNode; gain: GainNode };

/** Local, gesture-started playback. Decoded clips and the output context are shared. */
export class MediaAudio {
  private context?: AudioContext;
  private readonly buffers = new Map<MediaDevice, Promise<AudioBuffer>>();
  private readonly pending = new Map<MediaDevice, symbol>();
  private readonly playing = new Map<MediaDevice, Playback>();
  private disposed = false;
  private reportError: (failed: boolean) => void;

  constructor(reportError: (failed: boolean) => void) {
    this.reportError = reportError;
  }

  private buffer(context: AudioContext, device: MediaDevice) {
    let clip = this.buffers.get(device);
    if (!clip) {
      clip = fetch(`/media/audio/${device}.wav`).then(response => {
        if (!response.ok) throw new Error(`Audio file unavailable (${response.status})`);
        return response.arrayBuffer();
      }).then(data => context.decodeAudioData(data)).catch(error => {
        this.buffers.delete(device);
        throw error;
      });
      this.buffers.set(device, clip);
    }
    return clip;
  }

  /** Returns the clip duration in milliseconds, zero on failure, or undefined if superseded. */
  async play(device: MediaDevice) {
    if (this.disposed) return;
    this.stop(device);
    const request = Symbol(device);
    this.pending.set(device, request);
    try {
      const context = this.context ??= new AudioContext({ latencyHint: 'interactive' });
      // Resume before awaiting the file so WebKit still has the initiating gesture.
      const ready = context.state === 'running' ? Promise.resolve() : context.resume();
      const [, clip] = await Promise.all([ready, this.buffer(context, device)]);
      if (this.pending.get(device) !== request) return;

      const source = context.createBufferSource();
      const gain = context.createGain();
      const playback = { source, gain };
      source.buffer = clip;
      source.loop = device === 'tv';
      gain.gain.value = 0;
      source.connect(gain);
      gain.connect(context.destination);
      source.onended = () => {
        source.disconnect();
        gain.disconnect();
        if (this.playing.get(device) === playback) {
          this.playing.delete(device);
          this.mixTV();
        }
      };
      source.start();
      this.playing.set(device, playback);
      if (device !== 'tv') gain.gain.setTargetAtTime(.68, context.currentTime, .009);
      this.mixTV();
      this.reportError(false);
      return clip.duration * 1000;
    } catch (error) {
      if (this.pending.get(device) !== request) return;
      console.warn(`Local audio could not play for ${device}.`, error);
      this.reportError(true);
      return 0;
    } finally {
      if (this.pending.get(device) === request) this.pending.delete(device);
    }
  }

  private mixTV() {
    const tv = this.playing.get('tv');
    if (!tv || !this.context || this.context.state === 'closed') return;
    const speaking = this.playing.size > 1;
    tv.gain.gain.setTargetAtTime(speaking ? .085 : .26, this.context.currentTime, .09);
  }

  stop(device: MediaDevice) {
    this.pending.delete(device);
    const playback = this.playing.get(device);
    if (!playback || !this.context) return;
    this.playing.delete(device);
    const now = this.context.currentTime;
    playback.gain.gain.setTargetAtTime(0, now, .009);
    playback.source.stop(now + .045);
    this.mixTV();
  }

  dispose() {
    this.disposed = true;
    this.pending.clear();
    this.playing.clear();
    this.buffers.clear();
    if (this.context && this.context.state !== 'closed') void this.context.close();
  }
}
