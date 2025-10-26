fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bsnck_cannabis'
author 'Barsnack'
version '0.1.0'
description 'In-depth cannabis growing system for Qbox'

-- Dependencies
dependencies {
    'ox_lib',
    'ox_inventory',
    'ox_target',
    'oxmysql'
}

-- Shared config + helpers used on both sides
shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'locales/en.lua',
    'helpers/utils.lua',
    'helpers/constants.lua',
    'helpers/player.lua',
    'helpers/notify.lua'
}

-- Server-only helpers/files
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'helpers/framework.lua',
    'helpers/inventory.lua',
    'helpers/db.lua',
    'server/main.lua'
}

-- Client-only files
client_scripts {
    'weed/client.lua',
    'client/main.lua'
}
