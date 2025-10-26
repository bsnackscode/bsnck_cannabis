Locales = {
    -- ── Startup / Dependency checks ───────────────────────────────────────────
    err_missing_ox_lib       = '^1Missing dependency:^7 ox_lib is required. Install and start ^3ox_lib^7.',
    err_missing_ox_inventory = '^1Missing dependency:^7 ox_inventory is required. Install and start ^3ox_inventory^7.',

    -- ── Generic status / feedback ─────────────────────────────────────────────
    startup_ok               = 'Server bootstrap OK.',
    action_success           = 'Action completed successfully.',
    action_failed            = 'Action failed. Please try again.',

    -- ── Economy / inventory (reusable lines) ──────────────────────────────────
    cash_added               = 'You received $%s.',
    item_added               = 'You received %sx %s.',
    item_removed             = 'Removed %sx %s.',
    item_not_enough          = 'You do not have enough %s.',

    -- ── DB adapter (only shown if a feature calls DB without oxmysql) ─────────
    err_db_unavailable       = '^1Database unavailable:^7 oxmysql is not running or not installed.',
    err_db_query_failed      = '^1Database error:^7 query failed.',
}
