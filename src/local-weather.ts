import { useEffect, useState } from 'react';

export const WEATHER_CITY = 'Indaiatuba';
export const WEATHER_SOURCE = 'Open-Meteo';

const endpoint = 'https://api.open-meteo.com/v1/forecast?latitude=-23.09&longitude=-47.21'
  + '&current=temperature_2m,weather_code,cloud_cover,precipitation,rain,showers,wind_speed_10m,wind_gusts_10m,wind_direction_10m,is_day'
  + '&timeformat=unixtime';
const cacheKey = 'hsh-weather-indaiatuba-v1';
const refreshInterval = 10 * 60 * 1000;
const cacheLifetime = 2 * 60 * 60 * 1000;

export type LocalWeather = {
  temperature: number;
  code: number;
  cloudCover: number;
  precipitation: number;
  rain: number;
  windSpeed: number;
  windGusts: number;
  windDirection: number;
  isDay: boolean;
  observedAt: number;
};

type WeatherState = {
  weather: LocalWeather | null;
  status: 'loading' | 'live' | 'cached' | 'unavailable';
};

type WeatherBridge = { postMessage(message: { action: 'current' }): Promise<string> };
type WeatherWindow = Window & { webkit?: { messageHandlers?: { weather?: WeatherBridge } } };

function record(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === 'object' ? value as Record<string, unknown> : {};
}

function inRange(value: unknown, min: number, max: number): value is number {
  return typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max;
}

function isWeather(value: unknown): value is LocalWeather {
  const weather = record(value);
  return inRange(weather.temperature, -100, 70)
    && inRange(weather.code, 0, 99) && Number.isInteger(weather.code)
    && inRange(weather.cloudCover, 0, 100)
    && inRange(weather.precipitation, 0, 500)
    && inRange(weather.rain, 0, 500)
    && inRange(weather.windSpeed, 0, 500)
    && inRange(weather.windGusts, 0, 500)
    && inRange(weather.windDirection, 0, 360)
    && typeof weather.isDay === 'boolean'
    && inRange(weather.observedAt, 1, 8.64e15);
}

export function parseLocalWeather(value: unknown): LocalWeather | null {
  const current = record(record(value).current);
  const { rain, showers, is_day, time } = current;
  if (!inRange(rain, 0, 500) || !inRange(showers, 0, 500) || (is_day !== 0 && is_day !== 1)
    || !inRange(time, 1, 8.64e12)) return null;
  const weather = {
    temperature: current.temperature_2m,
    code: current.weather_code,
    cloudCover: current.cloud_cover,
    precipitation: current.precipitation,
    rain: rain + showers,
    windSpeed: current.wind_speed_10m,
    windGusts: current.wind_gusts_10m,
    windDirection: current.wind_direction_10m,
    isDay: is_day === 1,
    observedAt: time * 1000,
  };
  return isWeather(weather) ? weather : null;
}

async function fetchCurrentWeather(signal: AbortSignal): Promise<LocalWeather> {
  const bridge = (window as WeatherWindow).webkit?.messageHandlers?.weather;
  let data: unknown;
  if (bridge) {
    data = JSON.parse(await bridge.postMessage({ action: 'current' }));
  } else {
    const response = await fetch(endpoint, { signal, cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer' });
    if (!response.ok) throw new Error(`Open-Meteo HTTP ${response.status}`);
    data = await response.json();
  }
  const weather = parseLocalWeather(data);
  if (!weather) throw new Error('Invalid current weather from Open-Meteo');
  return weather;
}

function isRecent(weather: LocalWeather): boolean {
  return Date.now() - weather.observedAt <= cacheLifetime;
}

function readCachedWeather(): LocalWeather | null {
  try {
    const cached = JSON.parse(localStorage.getItem(cacheKey) ?? 'null');
    if (isWeather(cached) && isRecent(cached)) return cached;
  } catch {
    // The scene can load even when storage is unavailable.
  }
  return null;
}

export function useLocalWeather(): WeatherState {
  const [state, setState] = useState<WeatherState>(() => {
    const weather = readCachedWeather();
    return { weather, status: weather ? 'cached' : 'loading' };
  });

  useEffect(() => {
    let request: AbortController | null = null;
    let lastAttempt = 0;
    let lastRequestFailed = false;
    let disposed = false;

    async function refresh() {
      if (disposed || request || document.hidden || Date.now() - lastAttempt < refreshInterval) return;
      lastAttempt = Date.now();
      const attempt = new AbortController();
      request = attempt;
      const timeout = window.setTimeout(() => attempt.abort(), 12_000);
      try {
        const weather = await fetchCurrentWeather(attempt.signal);
        if (disposed) return;
        if (!isRecent(weather)) throw new Error('Outdated current weather from Open-Meteo');
        lastRequestFailed = false;
        setState(current => {
          if (current.weather && current.weather.observedAt > weather.observedAt) {
            return { weather: current.weather, status: 'cached' };
          }
          return { weather, status: 'live' };
        });
        const cached = readCachedWeather();
        if (!cached || cached.observedAt <= weather.observedAt) {
          try { localStorage.setItem(cacheKey, JSON.stringify(weather)); } catch { /* In-memory fallback. */ }
        }
      } catch {
        lastRequestFailed = true;
        if (!disposed) setState(current => {
          const weather = current.weather && isRecent(current.weather) ? current.weather : null;
          return { weather, status: weather ? 'cached' : 'unavailable' };
        });
      } finally {
        window.clearTimeout(timeout);
        request = null;
      }
    }

    function handleOnline() {
      if (lastRequestFailed) lastAttempt = 0;
      void refresh();
    }

    const startup = window.setTimeout(refresh, 0);
    const timer = window.setInterval(refresh, refreshInterval);
    document.addEventListener('visibilitychange', refresh);
    window.addEventListener('online', handleOnline);
    return () => {
      disposed = true;
      request?.abort();
      window.clearTimeout(startup);
      window.clearInterval(timer);
      document.removeEventListener('visibilitychange', refresh);
      window.removeEventListener('online', handleOnline);
    };
  }, []);

  return state;
}
