; REBOOT.COM - warm restart through the BIOS, as Ctrl-Alt-Del does: sets the warm boot flag
; (0040:0072 = 1234h) and jumps to the reset vector. For reboot tests driven by the remote
; keyboard, which cannot press a three-key chord.
;   nasm -f bin -o REBOOT.COM reboot.asm
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        org 100h
        mov ax, 40h
        mov ds, ax
        mov word [72h], 1234h
        jmp 0FFFFh:0000h
