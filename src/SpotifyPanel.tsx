import { useEffect, useRef, useState } from 'react';
import { ArrowUpRight, Mic, Pause, Play, RotateCw, Search, Settings, X } from 'lucide-react';
import type { EchoRoom } from './media-simulation';
import { requestSpotify, type ConnectDevice, type SpotifyStatus, type SpotifyTrack } from './spotify-connect';
import './spotify-panel.css';

const names: Record<EchoRoom, string> = { living: 'Sala', office: 'Escritório', kitchen: 'Cozinha' };
const redirect = 'homesweethomespotify://callback';

type Props = {
  room: EchoRoom;
  status: SpotifyStatus;
  onStatus: (status: SpotifyStatus) => void;
  onClose: () => void;
};

export function SpotifyPanel({ room, status, onStatus, onClose }: Props) {
  const dialog = useRef<HTMLDialogElement>(null);
  const input = useRef<HTMLInputElement>(null);
  const operation = useRef(false);
  const [clientID, setClientID] = useState(status.clientID || status.draftID || '');
  const [editingAccount, setEditingAccount] = useState(false);
  const [accountOpen, setAccountOpen] = useState(false);
  const [devices, setDevices] = useState<ConnectDevice[] | null>(null);
  const [query, setQuery] = useState('');
  const [tracks, setTracks] = useState<SpotifyTrack[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [feedback, setFeedback] = useState('');
  const [error, setError] = useState('');
  const settingUp = !status.clientID || editingAccount;
  const speaker = status.speakers[room];
  const hasResults = !!tracks?.length;

  async function perform(action: () => Promise<void>) {
    if (operation.current) return;
    operation.current = true;
    setBusy(true);
    setError('');
    setFeedback('');
    try { await action(); }
    catch (reason) {
      setError(reason instanceof Error ? reason.message : String(reason));
      if (status.clientID) {
        try {
          const current = await requestSpotify<SpotifyStatus>({ action: 'status' });
          if (!current.clientID) {
            onStatus(current);
            setClientID(current.draftID || clientID);
            setTracks(null);
            setDevices(null);
          }
        } catch {
          // Keep the original action error visible if the session status is also unavailable.
        }
      }
    }
    finally { operation.current = false; setBusy(false); }
  }

  useEffect(() => {
    dialog.current?.showModal();
    if (status.clientID && !speaker) {
      void perform(async () => setDevices(await requestSpotify({ action: 'devices' })));
    }
    // Each panel is mounted for one Echo. Refreshes after setup are explicit.
  }, []);
  useEffect(() => {
    if (speaker && !settingUp) input.current?.focus();
  }, [speaker, settingUp]);

  function connect() {
    void perform(async () => {
      onStatus(await requestSpotify({ action: 'connect', clientID }));
      setEditingAccount(false);
      setAccountOpen(false);
      setTracks(null);
      setDevices(await requestSpotify({ action: 'devices' }));
    });
  }

  function bind(id: string) {
    void perform(async () => onStatus(await requestSpotify({ action: 'bind', room, id })));
  }

  function search() {
    void perform(async () => {
      setTracks(null);
      setTracks(await requestSpotify({ action: 'search', query }));
    });
  }

  function play(track: SpotifyTrack) {
    void perform(async () => {
      const target = await requestSpotify<{ name: string }>({ action: 'play', room, track: track.id });
      setFeedback(`Comando enviado para ${target.name}.`);
    });
  }

  function dictate() {
    input.current?.focus();
    void perform(() => requestSpotify({ action: 'dictate' }));
  }

  return <dialog ref={dialog} className="spotify-panel" data-results={hasResults} lang="pt-BR"
    aria-labelledby="spotify-title" aria-describedby="spotify-room" onClose={onClose}
    onKeyDown={event => {
      if (event.key === 'Escape' && !event.nativeEvent.isComposing) {
        event.preventDefault();
        event.stopPropagation();
        dialog.current?.close();
      }
    }}>
    <header className="spotify-header">
      <button type="button" className="spotify-close" onClick={() => dialog.current?.close()} aria-label="Fechar Spotify Connect">
        <X size={23} aria-hidden="true"/>
      </button>
      <h2 id="spotify-title">Spotify Connect</h2>
      {!settingUp && <button type="button" className="spotify-account-toggle" aria-label="Conta e privacidade"
        aria-expanded={accountOpen} aria-controls={accountOpen ? 'spotify-account' : undefined}
        onClick={() => setAccountOpen(open => !open)}>
        <Settings size={20} aria-hidden="true"/>
      </button>}
    </header>
    <div className="spotify-content">
    <h3 id="spotify-room">{names[room]}</h3>
    {settingUp ? <form className="spotify-setup" onSubmit={event => { event.preventDefault(); connect(); }}>
      <p>Autorize sua conta Premium no Spotify para tocar no Echo deste cômodo. Na primeira configuração, cadastre este endereço de retorno no seu app do Spotify for Developers.</p>
      <code className="spotify-redirect">{redirect}</code>
      <label>Client ID<input className="spotify-field" value={clientID}
        onChange={event => setClientID(event.target.value)} autoCapitalize="off" autoCorrect="off" spellCheck={false}/></label>
      <div className="spotify-actions">
        {editingAccount && <button type="button" className="spotify-button" disabled={busy} onClick={() => setEditingAccount(false)}>Cancelar</button>}
        <button type="button" className="spotify-button" disabled={busy}
          onClick={() => void perform(() => requestSpotify({ action: 'dashboard' }))}><ArrowUpRight size={16} aria-hidden="true"/> Painel do Spotify</button>
        <button className="spotify-button spotify-primary" disabled={busy || !clientID.trim()}>Vincular Spotify</button>
      </div>
    </form> : <>
      {speaker && <form className="spotify-search" onSubmit={event => { event.preventDefault(); search(); }}>
        <label htmlFor="spotify-query">Música ou artista</label>
        <div className="spotify-search-row">
          <div className="spotify-search-field">
            <Search size={19} aria-hidden="true"/>
            <input ref={input} id="spotify-query" type="search" value={query} onChange={event => setQuery(event.target.value)}
              maxLength={200} placeholder="Nome da faixa ou artista"/>
            <button type="button" className="spotify-icon" disabled={busy} onClick={dictate} aria-label="Ditar busca"
              title="Usar o Ditado do macOS"><Mic size={18} aria-hidden="true"/></button>
          </div>
          <button className="spotify-button spotify-primary spotify-submit" disabled={busy || !query.trim()}>Buscar</button>
        </div>
      </form>}
      {tracks && <section className="spotify-results" aria-label="Faixas do Spotify">
        {!tracks.length && <p>Nenhuma faixa encontrada.</p>}
        {hasResults && <ul>{tracks.map(track => <li key={track.id}>
          <div className="spotify-track"><strong>{track.name}</strong><small>{track.artist}</small></div>
          <button type="button" className="spotify-icon" aria-label={`Abrir ${track.name} no Spotify`} disabled={busy}
            onClick={() => void perform(() => requestSpotify({ action: 'openSpotify', track: track.id }))}><ArrowUpRight size={18} aria-hidden="true"/></button>
          <button className="spotify-button spotify-track-play" type="button" disabled={busy} onClick={() => play(track)}
            aria-label={`Tocar ${track.name}`}><Play size={14} fill="currentColor" aria-hidden="true"/> Tocar</button>
        </li>)}</ul>}
      </section>}
      <div className="spotify-speaker">
        {speaker && (!hasResults || devices) && <p>Reproduzir em <strong>{speaker.name}</strong></p>}
        {devices && <label>Echo do cômodo<select className="spotify-field" value={devices.some(device => device.id === speaker?.id) ? speaker?.id ?? '' : ''}
          disabled={busy} onChange={event => bind(event.target.value)}>
          <option value="">{speaker ? 'Remover associação' : 'Selecione um aparelho'}</option>
          {devices.map(device => <option key={device.id} value={device.id} disabled={!device.available}>{device.name}{device.available ? '' : ' (restrito)'}</option>)}
        </select></label>}
        {!speaker && <p>Se o Echo não aparecer, inicie o Spotify nele e atualize a lista.</p>}
        <div className="spotify-actions">
          <button type="button" className="spotify-button" disabled={busy} onClick={() => void perform(async () => setDevices(await requestSpotify({ action: 'devices' })))}>
            <RotateCw size={16} aria-hidden="true"/> {speaker && !devices ? 'Trocar Echo' : 'Atualizar aparelhos'}
          </button>
          {speaker && <button type="button" className="spotify-button" disabled={busy} onClick={() => void perform(async () => {
            const target = await requestSpotify<{ name: string }>({ action: 'pause', room });
            setFeedback(`Pausa enviada para ${target.name}.`);
          })}><Pause size={15} aria-hidden="true"/> Pausar</button>}
          <button type="button" className="spotify-button" disabled={busy}
            onClick={() => void perform(() => requestSpotify({ action: 'openSpotify' }))}><ArrowUpRight size={16} aria-hidden="true"/> Abrir Spotify</button>
        </div>
      </div>
      {accountOpen && <section id="spotify-account" className="spotify-account" aria-labelledby="spotify-account-title">
        <h4 id="spotify-account-title">Conta e privacidade</h4>
        <p>O app envia ao Spotify a busca e o aparelho escolhido. A sessão fica no Chaves do macOS e os aparelhos associados ficam neste Mac. Desvincular remove esses dados locais.</p>
        <div className="spotify-actions">
          <button type="button" className="spotify-button" disabled={busy} onClick={() => setEditingAccount(true)}>Vincular novamente</button>
          <button type="button" className="spotify-button spotify-destructive" disabled={busy} onClick={() => void perform(async () => {
            onStatus(await requestSpotify({ action: 'disconnect' }));
            setAccountOpen(false);
            setTracks(null);
            setDevices(null);
            setClientID('');
          })}>Desvincular conta</button>
        </div>
      </section>}
    </>}
    {busy && <p role="status">Aguarde…</p>}
    {feedback && <p role="status">{feedback}</p>}
    {error && <p className="spotify-error" role="alert">{error}</p>}
    </div>
  </dialog>;
}
