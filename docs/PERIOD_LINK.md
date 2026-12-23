# Period dates from another app (LunaCare)

FitVoice opens on this link and asks the user before it keeps anything:

    fitvoice://open/period?start=2026-12-20&cycle=28&length=5

- `start`: first day of the last period, required, at most 120 days ago
- `cycle`: days from one start to the next, 15 to 90, optional
- `length`: days of bleeding, 1 to 14, optional

FitVoice then asks on the expected days whether workouts should be easier. Dates stay on the phone.

## In LunaCare, while it is a website

Its data is encrypted inside the browser, so no other app can read it. The user has to press a button there, for
example after marking a period. In the Next.js source, with the `periods` records (`{ id, profileId, start, end? }`):

```tsx
export function SendToFitVoice({ periods, cycle }: {
  periods: { start: string; end?: string }[]; cycle?: number;
}) {
  const last = [...periods].sort((a, b) => b.start.localeCompare(a.start))[0];
  if (!last || !/Android/.test(navigator.userAgent)) return null;
  const q = new URLSearchParams({ start: last.start });
  if (cycle) q.set("cycle", String(Math.round(cycle)));
  return <a href={`fitvoice://open/period?${q}`}>Send to FitVoice</a>;
}
```

Only for the user's own profile, never for another family member's, and never in discreet mode.

## Once LunaCare is an Android app

Two ways to make it automatic:

1. Both apps signed with the same key: LunaCare offers a ContentProvider guarded by a `signature` permission, FitVoice
   reads it. Nothing leaves the phone and no other app can ask.
2. Health Connect (`MenstruationPeriodRecord`): works with other period apps too, but the Play Store wants a health
   data declaration from both apps.
