fx_version 'cerulean'
game 'gta5'

author 'jonathan0626'
description 'ESX AFK zones with server-timed rewards'

dependencies { 'es_extended', '/onesync' }
shared_scripts { '@es_extended/imports.lua', 'config.lua', 'shared/rules.lua' }
server_script 'server/main.lua'
client_script 'client/main.lua'

ui_page 'html/index.html'
nui_callback_strict_mode 'true'
files { 'html/index.html', 'html/script.js', 'html/style.css' }
