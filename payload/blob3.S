    .section .rodata
    .globl core_so, core_so_end, script, script_end, script0, script0_end, script1, script1_end, script2, script2_end, script3, script3_end, script4, script4_end, script5, script5_end
    .balign 16
core_so: .incbin "build/ingame.so"
core_so_end:
script: .incbin "ingame/coop3.lua"
script_end:
script0: .incbin "ingame/antes3.lua"
script0_end:
script1: .incbin "ingame/dibujo.lua"
script1_end:
script2: .incbin "ingame/piezas.lua"
script2_end:
script3: .incbin "ingame/jugador.lua"
script3_end:
script4: .incbin "ingame/menu.lua"
script4_end:
script5: .incbin "ingame/session.lua"
script5_end:
    .section .note.GNU-stack,"",@progbits
