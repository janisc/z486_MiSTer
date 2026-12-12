; GUSSVGA.COM - the Gravis UltraSound and the SVGA framebuffer at work together.
;   nasm -f bin -o GUSSVGA.COM gussvga.asm
; On z486 both memories live in the HPS DDR3 behind one port: the framebuffer (CPU aperture and the
; native output's line fetcher) and the GUS sample memory. This runs them all at once and counts errors.
;   GUSSVGA      start 14 GUS voices (voice 0 = a quiet 172 Hz tone, 13 silent ones that walk through a test
;                pattern in the card's memory, so the card fetches from many places), set VBE mode 101h
;                (640x480, 256 colours), fill the picture with a pattern, and for about 20 seconds read the
;                picture memory and the card memory back while the picture is on screen. Then text mode
;                and the counters. The picture is static: a screenshot must equal the one of GUSSVGA N.
;   GUSSVGA N    the same without starting the voices (reference).
;   GUSSVGA F    voices started, but the loop leaves the picture memory alone: only the line fetcher of the
;                video output and the card use the port.
;   GUSSVGA T    voices started, no SVGA mode at all: the loop runs in text mode (card alone on the port).
;   GUSSVGA S    only stop the voices.
; Card at 240h (ULTRASND=240,7,7,7,7).
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        cpu 386
        org 100h

BASE    equ 240h
GMIX    equ BASE
GVOICE  equ BASE+102h
GREG    equ BASE+103h
GLOW    equ BASE+104h
GHIGH   equ BASE+105h
GDRAM   equ BASE+107h
NVOICE  equ 14
TICKS   equ 364                         ; about 20 s of BIOS ticks
CHUNK   equ 2048                        ; framebuffer bytes checked per pass

start:
        cld
        mov si, 81h
.sk:    lodsb
        cmp al, ' '
        je .sk
        and al, 0DFh
        mov [mode], al                  ; 'N', 'S' or 0Dh
        mov dx, m_banner
        call puts
        cmp byte [mode], 'S'
        jne .go
        call voices_off
        mov dx, m_stopped
        call puts
        jmp exit

.go:    ; ---------------------------------------------------------------- GF1 reset, 14 voices, DAC on
        mov bl, 4Ch
        xor al, al
        call g_w8
        call delay
        mov bl, 4Ch
        mov al, 1
        call g_w8
        call delay
        mov dx, GMIX
        mov al, 08h
        out dx, al
        mov bl, 0Eh
        mov al, 0C0h | (NVOICE-1)
        call g_w8
        mov bl, 4Ch
        mov al, 3
        call g_w8

        ; tone: one triangle period, 256 bytes at card address 00000h
        xor bp, bp
        xor ch, ch
        mov si, tone
.t:     mov cl, [si]
        call g_poke
        inc si
        inc bp
        cmp bp, 256
        jb .t

        ; test pattern: 64 KB at card address 40000h, value = (low ^ high) + 33h
        mov bl, 44h
        mov al, 4
        call g_w8
        xor bp, bp
.p:     mov bl, 43h
        mov ax, bp
        call g_w16
        mov ax, bp
        xor al, ah
        add al, 33h
        mov dx, GDRAM
        out dx, al
        inc bp
        jnz .p

        cmp byte [mode], 'N'
        je .novoice
        call voices_on
        call delay
        xor al, al
        call g_pos
        mov [pos0a], eax
        mov al, NVOICE-1
        call g_pos
        mov [pos13a], eax
.novoice:

        ; ---------------------------------------------------------------- VBE mode 101h, pattern in five banks
        cmp byte [mode], 'T'
        je timed
        mov ax, 4F02h
        mov bx, 0101h
        int 10h
        cmp ax, 004Fh
        je .modeok
        mov dx, m_nomode
        call puts
        jmp finish
.modeok:
        xor bx, bx
.fb:    mov [bank], bl
        call set_bank
        xor di, di
.fl:    call fbval
        stosb
        or di, di
        jnz .fl
        mov bl, [bank]
        inc bl
        cmp bl, 5
        jb .fb

        ; ---------------------------------------------------------------- about 20 s of reading everything back
timed:  call get_ticks
        mov [t0], ax
pass:   cmp byte [mode], 'F'
        je .nowr
        cmp byte [mode], 'T'
        je .nowr
        mov ax, [iter]
        xor dx, dx
        mov cx, 5
        div cx
        mov [bank], dl
        call set_bank
        mov di, [iter]
        shl di, 11
        mov cx, CHUNK
.rd:    call fbval
        cmp al, [es:di]
        je .ok
        inc dword [fb_bad]
.ok:    inc di
        loop .rd
        add dword [fb_n], CHUNK
        test byte [iter], 3             ; every fourth pass: write the same bytes again
        jnz .nowr
        sub di, CHUNK
        mov cx, CHUNK
.wr:    call fbval
        stosb
        loop .wr
        add dword [fb_w], CHUNK
.nowr:
        ; card memory: 256 bytes of the test pattern
        mov bl, 44h
        mov al, 4
        call g_w8
        mov bp, [iter]
        shl bp, 8
        mov cx, 256
.gr:    mov bl, 43h
        mov ax, bp
        call g_w16
        mov dx, GDRAM
        in al, dx
        mov bx, bp
        xor bl, bh
        add bl, 33h
        cmp al, bl
        je .gok
        inc dword [gus_bad]
        cmp dword [gus_bad], 8          ; keep the first eight: address, expected, read
        ja .gok
        mov di, [lptr]
        mov [di], bp
        mov [di+2], bl
        mov [di+3], al
        add word [lptr], 4
.gok:   inc bp
        loop .gr
        add dword [gus_n], 256
        ; card memory: one byte written at 80000h + pass and read back
        mov bl, 44h
        mov al, 8
        call g_w8
        mov bl, 43h
        mov ax, [iter]
        call g_w16
        mov dx, GDRAM
        mov al, [iter]
        not al
        out dx, al
        in al, dx
        mov ah, [iter]
        not ah
        cmp al, ah
        je .wok
        inc dword [gusw_bad]
.wok:   inc dword [gusw_n]
        ; voice registers: the loop start (two 16-bit registers) of a voice outside the 14 active ones,
        ; written one after the other and read back
        mov dx, GVOICE
        mov al, 20
        out dx, al
        mov bl, 02h
        mov ax, [iter]
        and ax, 1FFFh
        call g_w16
        mov bl, 03h
        mov ax, [iter]
        not ax
        and ax, 0FE00h
        call g_w16
        mov bl, 82h
        call g_r16
        and ax, 1FFFh
        mov cx, [iter]
        and cx, 1FFFh
        cmp ax, cx
        jne .vbad
        mov bl, 83h
        call g_r16
        and ax, 0FE00h
        mov cx, [iter]
        not cx
        and cx, 0FE00h
        cmp ax, cx
        je .vok
.vbad:  inc dword [vr_bad]
.vok:   inc dword [vr_n]
        inc word [iter]
        call get_ticks
        sub ax, [t0]
        cmp ax, TICKS
        jb pass

        cmp byte [mode], 'N'
        je .nopos
        xor al, al
        call g_pos
        mov [pos0b], eax
        mov al, NVOICE-1
        call g_pos
        mov [pos13b], eax
.nopos:
        mov ax, 0003h
        int 10h

finish: ; ---------------------------------------------------------------- report
        cmp byte [mode], 'N'
        je .ref
        call voices_off
        mov dx, m_voices
        call puts
        mov eax, [pos0a]
        cmp eax, [pos0b]
        call yesno
        mov dx, m_v13
        call puts
        mov eax, [pos13a]
        cmp eax, [pos13b]
        call yesno
        call crlf
        jmp .cnt
.ref:   mov dx, m_novoices
        call puts
.cnt:   mov dx, m_fb
        call puts
        mov eax, [fb_n]
        call hex32
        mov dx, m_bad
        call puts
        mov eax, [fb_bad]
        call hex32
        mov dx, m_rew
        call puts
        mov eax, [fb_w]
        call hex32
        call crlf
        mov dx, m_gus
        call puts
        mov eax, [gus_n]
        call hex32
        mov dx, m_bad
        call puts
        mov eax, [gus_bad]
        call hex32
        call crlf
        mov dx, m_gusw
        call puts
        mov eax, [gusw_n]
        call hex32
        mov dx, m_bad
        call puts
        mov eax, [gusw_bad]
        call hex32
        call crlf
        mov dx, m_vr
        call puts
        mov eax, [vr_n]
        call hex32
        mov dx, m_bad
        call puts
        mov eax, [vr_bad]
        call hex32
        call crlf
        mov si, list
.l:     cmp si, [lptr]
        jae exit
        mov dx, m_at
        call puts
        mov ax, [si]
        call hex16
        mov dx, m_exp
        call puts
        mov al, [si+2]
        call hex8
        mov dx, m_got
        call puts
        mov al, [si+3]
        call hex8
        call crlf
        add si, 4
        jmp .l
exit:   mov ax, 4C00h
        int 21h

; ---------------------------------------------------------------- framebuffer
set_bank:                               ; [bank] -> VBE windows A and B (the Tseng BIOS reads through B);
        mov ax, 4F05h                   ; leaves ES = A000h
        xor bx, bx
        xor dh, dh
        mov dl, [bank]
        int 10h
        mov ax, 4F05h
        mov bx, 0001h
        xor dh, dh
        mov dl, [bank]
        int 10h
        mov ax, 0A000h
        mov es, ax
        cld
        ret
fbval:                                  ; AL = pattern byte for [bank]:DI
        mov ax, di
        xor al, ah
        mov ah, [bank]
        shl ah, 4
        add al, ah
        ret
get_ticks:
        push ds
        xor ax, ax
        mov ds, ax
        mov ax, [046Ch]
        pop ds
        ret

; ---------------------------------------------------------------- voices
voices_on:
        xor di, di
.v:     mov dx, GVOICE
        mov ax, di
        out dx, al
        mov bl, 00h                     ; stopped while it is set up
        mov al, 03h
        call g_w8
        mov bl, 0Dh                     ; no volume ramp
        mov al, 03h
        call g_w8
        mov ax, di                      ; step 1.0 for the tone, a little more for each of the others
        shl ax, 6
        add ax, 0400h
        mov bl, 01h
        call g_w16
        or di, di
        jnz .silent
        xor ch, ch                      ; the tone: 00000h..000FFh, audible but quiet
        xor si, si
        mov word [vlen], 00FFh
        mov word [vvol], 0C800h
        jmp .set
.silent:
        mov ch, 4                       ; the others: 4 KB each inside the test pattern, volume 0
        mov si, di
        shl si, 12
        mov word [vlen], 0FFFh
        mov word [vvol], 0
.set:   mov bl, 02h
        call g_vaddr                    ; loop start
        mov bl, 0Ah
        call g_vaddr                    ; current position
        add si, [vlen]
        mov bl, 04h
        call g_vaddr                    ; loop end
        mov bl, 09h
        mov ax, [vvol]
        call g_w16
        mov bl, 0Ch
        mov al, 7
        call g_w8
        mov bl, 00h
        mov al, 08h                     ; running, 8-bit, looping forward
        call g_w8
        inc di
        cmp di, NVOICE
        jb .v
        ret

voices_off:
        xor di, di
.v:     mov dx, GVOICE
        mov ax, di
        out dx, al
        mov bl, 09h
        xor ax, ax
        call g_w16
        mov bl, 00h
        mov al, 03h
        call g_w8
        inc di
        cmp di, 32
        jb .v
        ret

g_vaddr:                                ; BL = "high" address register (the "low" one follows it),
        mov ax, si                      ; CH = address bits 19..16, SI = bits 15..0
        shr ax, 7
        mov dl, ch
        shl dl, 1
        or ah, dl
        call g_w16
        inc bl
        mov ax, si
        shl ax, 9
        call g_w16
        ret

g_pos:                                  ; AL = voice -> EAX = its current position registers (8Ah:8Bh)
        mov dx, GVOICE
        out dx, al
        mov dx, GREG
        mov al, 8Ah
        out dx, al
        mov dx, GLOW
        in ax, dx
        shl eax, 16
        mov dx, GREG
        mov al, 8Bh
        out dx, al
        mov dx, GLOW
        in ax, dx
        ret

; ---------------------------------------------------------------- GF1 registers
g_w8:                                   ; BL = register, AL = value
        push ax
        mov dx, GREG
        mov al, bl
        out dx, al
        pop ax
        mov dx, GHIGH
        out dx, al
        ret
g_r16:                                  ; BL = register -> AX, read at 3x4
        mov dx, GREG
        mov al, bl
        out dx, al
        mov dx, GLOW
        in ax, dx
        ret
g_w16:                                  ; BL = register, AX = value
        push ax
        mov dx, GREG
        mov al, bl
        out dx, al
        pop ax
        mov dx, GLOW
        out dx, ax
        ret
g_poke:                                 ; CH = address bits 19..16, BP = bits 15..0, CL = value
        mov bl, 43h
        mov ax, bp
        call g_w16
        mov bl, 44h
        mov al, ch
        call g_w8
        mov dx, GDRAM
        mov al, cl
        out dx, al
        ret

; ---------------------------------------------------------------- console
delay:  push cx
        mov cx, 8
.a:     push cx
        xor cx, cx
.b:     loop .b
        pop cx
        loop .a
        pop cx
        ret
puts:   mov ah, 9
        int 21h
        ret
crlf:   mov dx, m_crlf
        jmp puts
yesno:  mov dx, m_yes                   ; flags from a compare of before and after: equal = it did not move
        jne .p
        mov dx, m_no
.p:     jmp puts
hex32:  push eax
        shr eax, 16
        call hex16
        pop eax
hex16:  push ax
        mov al, ah
        call hex8
        pop ax
hex8:   push ax
        shr al, 4
        call .n
        pop ax
        and al, 0Fh
.n:     add al, '0'
        cmp al, '9'
        jbe .p
        add al, 7
.p:     mov dl, al
        mov ah, 2
        int 21h
        ret

m_banner   db 'GUSSVGA: GUS at 240h and VBE mode 101h together', 13, 10, '$'
m_stopped  db 'voices stopped', 13, 10, '$'
m_nomode   db 'VBE mode 101h not available', 13, 10, '$'
m_voices   db 'voices: 14 were running. Voice 0 moved: $'
m_v13      db '  voice 13 moved: $'
m_novoices db 'voices: none started (reference run)', 13, 10, '$'
m_fb       db 'picture memory read back: $'
m_gus      db 'card memory read back:    $'
m_gusw     db 'card write+read pairs:    $'
m_vr       db 'voice register pairs:     $'
m_bad      db '  mismatches: $'
m_rew      db '  rewritten: $'
m_yes      db 'yes$'
m_no       db 'NO$'
m_crlf     db 13, 10, '$'
m_at       db '  card address 4$'
m_exp      db ' expected $'
m_got      db ' read $'

mode    db 0
bank    db 0
        align 2
iter    dw 0
t0      dw 0
vlen    dw 0
vvol    dw 0
lptr    dw list
list    times 32 db 0
        align 4
fb_n    dd 0
fb_bad  dd 0
fb_w    dd 0
gus_n   dd 0
gus_bad dd 0
gusw_n  dd 0
gusw_bad dd 0
vr_n    dd 0
vr_bad  dd 0
pos0a   dd 0
pos0b   dd 0
pos13a  dd 0
pos13b  dd 0

tone:
%assign i 0
%rep 256
  %if i < 64
        db (i*2) & 0FFh
  %elif i < 192
        db (254 - i*2) & 0FFh
  %else
        db (i*2 - 512) & 0FFh
  %endif
%assign i i+1
%endrep
