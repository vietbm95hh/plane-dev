/**
 * Copyright (c) 2023-present Plane Software, Inc. and contributors
 * SPDX-License-Identifier: AGPL-3.0-only
 * See the LICENSE file for details.
 */

// Local-time schedule (in minutes since midnight):
// - light theme from 06:00 up to (not including) 17:30
// - dark theme from 17:30 up to (not including) 06:00
export const LIGHT_THEME_START_MINUTES = 6 * 60;
export const DARK_THEME_START_MINUTES = 17 * 60 + 30;

export const TIME_BASED_THEME_CHECK_INTERVAL_MS = 30_000;

export type TimeBasedTheme = "light" | "dark";

export const getTimeBasedTheme = (date: Date = new Date()): TimeBasedTheme => {
  const minutes = date.getHours() * 60 + date.getMinutes();
  return minutes >= LIGHT_THEME_START_MINUTES && minutes < DARK_THEME_START_MINUTES ? "light" : "dark";
};

// Runs in <head> before the app bundle so the first paint already uses the scheduled theme
// and next-themes picks it up from localStorage.
export const TIME_BASED_THEME_INIT_SCRIPT = `(function(){try{var n=new Date();var m=n.getHours()*60+n.getMinutes();var t=m>=${LIGHT_THEME_START_MINUTES}&&m<${DARK_THEME_START_MINUTES}?"light":"dark";try{localStorage.setItem("theme",t)}catch(e){}var r=document.documentElement;r.setAttribute("data-theme",t);r.style.colorScheme=t}catch(e){}})();`;
