/* What the loader carries inside: the core and the scripts. */
    .section .rodata
    .balign 16
    .macro blob name, file
    .globl \name, \name\()_end
\name: .incbin "\file"
\name\()_end:
    .endm
    blob core_so, "build/ingame.so"
    blob s_coop, "ingame/coop.lua"
    blob s_draw, "ingame/draw.lua"
    blob s_pieces, "ingame/pieces.lua"
    blob s_playable, "ingame/playable.lua"
    blob s_menu, "ingame/menu.lua"
    blob s_session, "ingame/session.lua"
    blob s_give, "ingame/give.lua"
    blob s_box, "ingame/box.lua"
    blob s_camera, "ingame/camera.lua"
    blob s_report, "ingame/report.lua"
    .section .note.GNU-stack,"",@progbits
