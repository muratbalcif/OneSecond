# OS-43E Notification Operations

Open **Applications → Reflex Rush → Notifications**. Read permissions control access to settings, campaigns, analytics, and templates. Campaign mutations and the push emergency switch require `notifications.campaign`. Existing OS-43B gateway and backend credentials remain in use.

## Campaign workflow

1. Create a draft with English and Turkish copy. Titles accept 80 characters and bodies accept 240. The server renders at most 160 characters of push body copy. Switch between the Android and iOS previews and review both locales.
2. Choose an allowlisted application destination. Campaigns omit routes that need a specific friend or duel entity. Enter an optional UTC schedule.
3. Add only supported segmentation. Use Android/iOS, EN/TR, minimum app version, minimum inactive days, and activity within a number of days. Empty filters include all otherwise eligible opted-in players. The backend still requires enabled push and announcements opt-in. Player level, participation filters and arbitrary preference filters are unsupported.
4. Save and open the draft. **Schedule campaign** sets a missing date to the current server time. Scheduled campaigns wait for manual activation. A future active campaign waits for its scheduled time.
5. **Preview audience** after scheduling. Review the estimate and the server-rendered copy. Activate with a reason and the exact campaign name. The same actor must have a successful preview of the current revision from the preceding five minutes. The HTTP API returns `409 CAMPAIGN_PREVIEW_REQUIRED` if that check fails. Repeat the preview after pausing before resuming.
6. Use **Queue a test notification** with an isolated player UUID from `ADMIN_TEST_PLAYER_IDS`. A successful response means queued. Confirm the test on the staging device independently. Tests still pass through worker preferences and delivery policy.
7. Pause to hold pending bulk work or cancel to stop remaining queued sends. Provider requests already in flight can still have been accepted. Worker recovery can retry a provider request if it crashed after acceptance and before recording the result. **Completed** means queueing finished. Campaign expiry is not an available transition.

Campaign counts show players enqueued, not devices reached. The dashboard's provider-accepted count uses sent outbox rows for which the provider accepted at least one token. Inbox opens are separate. Delivery events show worker outcome counts by notification kind. The API does not attribute per-campaign conversion, invalid-token counts, opt-outs or reactivation.

## Worker and templates

The automation page describes the existing OS-40 triggers and schedules for rewards, challenges, friend requests, duels, seasons and inactivity. The worker applies device permissions, category preferences, promotional opt-in, quiet hours and engagement budgets. Individual schedule editing and execution timestamps are unavailable. Use published catalog destinations and the supported sample variables in template previews. Templates are versioned in backend code and remain read-only.

## Emergency push stop

In the notification dashboard, confirm **Stop push notifications** with an incident reason. This calls the existing runtime kill switch and disables push and dependent features. Use **Restore push notifications** to restore the environment's settings. Read the worker and switch state afterward. The switch cannot enable an environment-disabled feature.
