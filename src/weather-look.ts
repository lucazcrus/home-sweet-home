import type { LocalWeather } from './local-weather';

export type WeatherCondition = 'clear' | 'partlyCloudy' | 'cloudy' | 'fog' | 'rain' | 'storm' | 'snow';

export function weatherLook(weather: LocalWeather | null) {
  if (!weather) return { condition: 'clear' as WeatherCondition, cloud: 0, rain: 0, windX: 0, windZ: 0 };

  const { code, rain, precipitation, cloudCover, windSpeed, windDirection } = weather;
  const storm = code >= 95;
  const snow = [71, 73, 75, 77, 85, 86].includes(code);
  const rainy = storm || [51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82].includes(code)
    || rain >= .01 || (!snow && precipitation >= .01);
  const fog = code === 45 || code === 48;
  const cover = Math.min(1, Math.max(0, cloudCover / 100));
  const condition: WeatherCondition = storm ? 'storm' : rainy ? 'rain' : snow ? 'snow' : fog ? 'fog' :
    code === 3 || cover >= .85 ? 'cloudy' : code === 2 || cover >= .3 ? 'partlyCloudy' : 'clear';
  const heavy = storm || [65, 67, 82].includes(code);
  const moderate = [55, 63, 66, 81].includes(code);
  const intensity = rainy ? Math.min(1, Math.max(heavy ? .74 : moderate ? .45 : .27, (rain || precipitation) * 1.25)) : 0;
  const cloud = Math.max(cover * .85, rainy ? .74 + .26 * intensity : fog || snow ? .9 : code === 3 ? .88 : code === 2 ? .45 : 0);

  // Weather reports the direction the wind comes from. The model's +Z points south.
  const angle = windDirection * Math.PI / 180;
  const wind = Math.min(1, Math.max(0, windSpeed / 45));
  return { condition, cloud, rain: intensity, windX: -Math.sin(angle) * wind, windZ: Math.cos(angle) * wind };
}
