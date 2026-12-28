/**
 * Copyright (c) 2023-present Plane Software, Inc. and contributors
 * SPDX-License-Identifier: AGPL-3.0-only
 * See the LICENSE file for details.
 */

import { useEffect, useState } from "react";
import { observer } from "mobx-react";

type TWeather = {
  temperature: number;
  weatherCode: number;
};

// Fallback location (Hà Nội) when the browser has not granted geolocation permission.
const DEFAULT_LOCATION = { latitude: 21.0285, longitude: 105.8542 };
const WEATHER_REFRESH_INTERVAL_MS = 15 * 60 * 1000;
const CLOCK_REFRESH_INTERVAL_MS = 10 * 1000;

const getWeatherMeta = (code: number): { icon: string; label: string } => {
  if (code === 0) return { icon: "☀️", label: "Trời quang" };
  if (code === 1) return { icon: "🌤️", label: "Ít mây" };
  if (code === 2) return { icon: "⛅", label: "Có mây" };
  if (code === 3) return { icon: "☁️", label: "Nhiều mây" };
  if (code === 45 || code === 48) return { icon: "🌫️", label: "Sương mù" };
  if (code >= 51 && code <= 57) return { icon: "🌦️", label: "Mưa phùn" };
  if (code >= 61 && code <= 67) return { icon: "🌧️", label: "Mưa" };
  if (code >= 71 && code <= 77) return { icon: "❄️", label: "Tuyết" };
  if (code >= 80 && code <= 82) return { icon: "🌦️", label: "Mưa rào" };
  if (code === 85 || code === 86) return { icon: "🌨️", label: "Mưa tuyết" };
  if (code >= 95) return { icon: "⛈️", label: "Dông" };
  return { icon: "🌡️", label: "Thời tiết" };
};

const resolveLocation = async (): Promise<{ latitude: number; longitude: number }> => {
  try {
    if (!navigator.geolocation || !navigator.permissions) return DEFAULT_LOCATION;
    const permission = await navigator.permissions.query({ name: "geolocation" });
    if (permission.state !== "granted") return DEFAULT_LOCATION;

    const position = await new Promise<GeolocationPosition>((resolve, reject) => {
      navigator.geolocation.getCurrentPosition(resolve, reject, {
        timeout: 5000,
        maximumAge: 10 * 60 * 1000,
      });
    });
    return { latitude: position.coords.latitude, longitude: position.coords.longitude };
  } catch {
    return DEFAULT_LOCATION;
  }
};

const fetchWeather = async (
  latitude: number,
  longitude: number,
  signal: AbortSignal
): Promise<TWeather | undefined> => {
  const url = `https://api.open-meteo.com/v1/forecast?latitude=${latitude}&longitude=${longitude}&current=temperature_2m,weather_code&timezone=auto`;
  const response = await fetch(url, { signal });
  if (!response.ok) return undefined;
  const data = (await response.json()) as {
    current?: { temperature_2m?: number; weather_code?: number };
  };
  if (typeof data.current?.temperature_2m !== "number" || typeof data.current?.weather_code !== "number") {
    return undefined;
  }
  return { temperature: data.current.temperature_2m, weatherCode: data.current.weather_code };
};

export const HeaderDateTimeWeather = observer(function HeaderDateTimeWeather() {
  const [now, setNow] = useState<Date | null>(null);
  const [weather, setWeather] = useState<TWeather | undefined>(undefined);

  useEffect(() => {
    setNow(new Date());
    const intervalId = window.setInterval(() => setNow(new Date()), CLOCK_REFRESH_INTERVAL_MS);
    return () => window.clearInterval(intervalId);
  }, []);

  useEffect(() => {
    let isCancelled = false;
    let controller: AbortController | undefined;

    const loadWeather = async () => {
      controller?.abort();
      controller = new AbortController();
      const { latitude, longitude } = await resolveLocation();
      if (isCancelled) return;
      try {
        const nextWeather = await fetchWeather(latitude, longitude, controller.signal);
        if (!isCancelled && nextWeather) setWeather(nextWeather);
      } catch {
        // Keep the previous value (or hide weather) when offline / request aborted.
      }
    };

    void loadWeather();
    const intervalId = window.setInterval(() => void loadWeather(), WEATHER_REFRESH_INTERVAL_MS);
    return () => {
      isCancelled = true;
      controller?.abort();
      window.clearInterval(intervalId);
    };
  }, []);

  if (!now) return null;

  const dateLabel = now.toLocaleDateString("vi-VN", { weekday: "short", day: "2-digit", month: "2-digit" });
  const timeLabel = now.toLocaleTimeString("vi-VN", { hour: "2-digit", minute: "2-digit", hour12: false });
  const weatherMeta = weather ? getWeatherMeta(weather.weatherCode) : undefined;
  const weatherTitle = weatherMeta && weather ? `${weatherMeta.label}, ${Math.round(weather.temperature)}°C` : undefined;

  return (
    <div
      className="flex shrink-0 items-center gap-1.5 rounded-md px-2 py-1 text-body-xs-medium text-secondary select-none"
      aria-label="Ngày giờ và thời tiết"
    >
      <span className="whitespace-nowrap">
        {dateLabel} · {timeLabel}
      </span>
      {weatherMeta && weather && (
        <>
          <span className="text-placeholder">•</span>
          <span className="whitespace-nowrap" title={weatherTitle}>
            <span aria-hidden>{weatherMeta.icon}</span> {Math.round(weather.temperature)}°C
          </span>
        </>
      )}
    </div>
  );
});
