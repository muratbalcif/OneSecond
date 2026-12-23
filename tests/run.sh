#!/usr/bin/env sh
set -eu

cd "$(dirname "$0")/.."
godot_bin="${GODOT_BIN:-godot}"
test_directory="$(mktemp -d)"
trap 'rm -rf "$test_directory"' EXIT
trap 'exit 1' HUP INT TERM

run_godot() (
    case "$*" in
        *res://tests/os43d_liveops.gd*|*res://tests/os43g_analytics.gd*)
            export ONESECOND_API_BASE_URL=http://invalid.test
            ;;
    esac
    log="$test_directory/godot-output.txt"
    if "$godot_bin" --headless --path . "$@" >"$log" 2>&1; then
        cat "$log"
        # Godot can return zero after a script or resource error.
        if grep -E '^(SCRIPT ERROR:|ERROR:)' "$log" |
            grep -vF 'Condition "ret != noErr" is true. Returning: ""' > /dev/null; then
            return 1
        fi
    else
        cat "$log"
        return 1
    fi
)

# Editor import can hang headless in some CI/agent environments. Allow skip.
if [ "${OS_SKIP_EDITOR_IMPORT:-0}" != "1" ]; then
    run_godot --editor --import --quit || true
fi
suite_status=0
run_suite() {
    if run_godot "$@"; then
        printf 'GODOT_SUITE PASS %s\n' "$*"
    else
        printf 'GODOT_SUITE FAIL %s\n' "$*"
        suite_status=1
    fi
}

run_suite --quit-after 10
run_suite res://tests/smoke.tscn -- gameplay_hud "$test_directory"
run_suite --script res://tests/os43d_liveops.gd -- "$test_directory"
run_suite --script res://tests/os43g_analytics.gd -- "$test_directory"
# Skips unless OS43_MINIGAMES_FIXTURE points at a backend-written /config document (tests/minigames-flow.sh).
run_suite --script res://tests/os43_minigame_sync.gd
run_suite res://tests/smoke.tscn -- smoke "$test_directory"
run_suite res://tests/smoke.tscn -- ui_redesign "$test_directory"
run_suite res://tests/smoke.tscn -- os30 "$test_directory"
run_suite res://tests/smoke.tscn -- os31 "$test_directory"
run_suite res://tests/smoke.tscn -- os45_support "$test_directory"
run_suite res://tests/smoke.tscn -- os51_invites "$test_directory"
run_suite res://tests/smoke.tscn -- os33 "$test_directory"
run_suite res://tests/smoke.tscn -- os34 "$test_directory"
run_suite res://tests/smoke.tscn -- os35 "$test_directory"
run_suite res://tests/smoke.tscn -- os36 "$test_directory"
run_suite res://tests/smoke.tscn -- os37 "$test_directory"
run_suite res://tests/smoke.tscn -- match_setup "$test_directory"
run_suite res://tests/smoke.tscn -- os45 "$test_directory"
run_suite res://tests/smoke.tscn -- os45_games "$test_directory"
run_suite res://tests/smoke.tscn -- os45_library "$test_directory"
run_suite res://tests/smoke.tscn -- os46_games "$test_directory"
run_suite res://tests/smoke.tscn -- os46_rotation "$test_directory"
run_suite res://tests/smoke.tscn -- os38 "$test_directory"
run_suite res://tests/smoke.tscn -- os39 "$test_directory"
run_suite res://tests/smoke.tscn -- os40 "$test_directory"
run_suite res://tests/smoke.tscn -- os41 "$test_directory"
run_suite res://tests/smoke.tscn -- os42 "$test_directory"
run_suite res://tests/smoke.tscn -- os43 "$test_directory"
run_suite res://tests/smoke.tscn -- os44 "$test_directory"
run_suite res://tests/smoke.tscn -- os45 "$test_directory"
run_suite res://tests/smoke.tscn -- os46 "$test_directory"
run_suite res://tests/smoke.tscn -- os47 "$test_directory"
run_suite res://tests/smoke.tscn -- os48 "$test_directory"
run_suite res://tests/smoke.tscn -- game_availability "$test_directory"
run_suite res://tests/smoke.tscn -- revive "$test_directory"
run_suite res://tests/smoke.tscn -- os49 "$test_directory"
run_suite res://tests/smoke.tscn -- reload "$test_directory"
run_suite res://tests/smoke.tscn -- matrix "$test_directory"
run_suite res://tests/smoke.tscn -- feedback "$test_directory"
run_suite res://tests/smoke.tscn -- sessions "$test_directory"
run_suite --script res://tests/os09_domain.gd
run_suite --script res://tests/os09_daily.gd
run_suite --script res://tests/os09_migration.gd -- "$test_directory"
run_suite --script res://tests/os11_catalog.gd
run_suite --script res://tests/os11_appearance.gd
run_suite --script res://tests/os11_economy_rules.gd
run_suite --script res://tests/os11_inventory.gd
run_suite --script res://tests/os11_migration.gd -- "$test_directory"
run_suite --script res://tests/os11_purchases.gd
run_suite --script res://tests/os11_ui.gd
run_suite --script res://tests/os11_wallet.gd
run_suite --script res://tests/os12_ad_provider.gd
run_suite --script res://tests/os12_purchase_provider.gd
run_suite --script res://tests/os12_purchase_service.gd
run_suite --script res://tests/os12_entitlements.gd
run_suite --script res://tests/os12_products.gd
run_suite --script res://tests/os12_ad_frequency.gd
run_suite --script res://tests/os12_reward_transactions.gd
run_suite --script res://tests/os12_offline.gd
run_suite --script res://tests/os12_consent.gd
run_suite --script res://tests/os12_reward_economy.gd
run_suite --script res://tests/os12_monetization_service.gd
run_suite --script res://tests/os12_ui.gd
run_suite --script res://tests/os12_admob_provider.gd
run_suite --script res://tests/os14_os15_ads.gd
run_suite --script res://tests/os16_onboarding.gd
run_suite --script res://tests/os17_purchases.gd
run_suite --script res://tests/os19_competition.gd
run_suite --script res://tests/os20_ranked.gd
run_suite --script res://tests/os20_1_ranked.gd
run_suite --script res://tests/os21_daily.gd
run_suite --script res://tests/os22_friends.gd
run_suite --script res://tests/os23_duels.gd
run_suite --script res://tests/os44_identity.gd
run_suite --script res://tests/os45_friends_ui.gd
run_suite --script res://tests/os24_seasons.gd
run_suite --script res://tests/os25_share_deeplink.gd
run_suite --script res://tests/os25_ads_placement.gd
run_suite --script res://tests/os27_result_session.gd
run_suite --script res://tests/os28_auth.gd
run_suite res://tests/smoke.tscn -- os29 "$test_directory"
run_suite res://tests/phone_bot_play.tscn
if sh tools/daily_short.sh self-test; then
    printf 'SHORT_SUITE PASS daily_short\n'
else
    printf 'SHORT_SUITE FAIL daily_short\n'
    suite_status=1
fi

exit "$suite_status"
