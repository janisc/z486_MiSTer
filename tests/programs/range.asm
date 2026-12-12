; RANGE.COM [hexmode] - which part of the 0..255 range reaches the screen? For telling a full-range video path
; from a limited one: an HDMI-to-VGA DAC behind MiSTer's direct video, a scaler, a capture device, or a real card.
;
; Sets a true-colour VBE mode (112h = 640x480 with 24 bits unless another is given; any mode with 24 or 32 bits
; per pixel, through the window of VBE 4F05) and shows five screens. RANGE 111 uses the 16-bit mode (5:6:5)
; instead, for a device that does not take the 24-bit mode's signal: green alone, which has 6 bits there, so the
; codes are 4 apart (0, 4, 8 ... 60, 65 ... 251, 255) and the screens show those:
;
;   1  DARK END      patches with the codes 0..31 on a black (0) screen, each with its number right under it
;   2  BRIGHT END    patches with the codes 224..255 on a white (255) screen
;   3  BLINK, DARK   one box on a black screen, flipping once a second between 0 and one code, which the
;                    arrow keys change (up / down one step, PgUp / PgDn eight): walk it down until the blink is
;                    gone. Nothing else on the screen is brighter than the dim text, so nothing masks a faint box
;                    (an earlier version had nine boxes side by side, and the bright ones hid the dim ones).
;   4  BLINK, BRIGHT the same on a white screen, between 255 and a code below it
;                    A small mark in the lower right corner flips with the box: it shows the rhythm, and a
;                    camera can tell the two halves of the blink by it.
;   5  RAMP          every code from 0 to 255, two pixels each, with marks at 0, 16, 128, 235 and 255
;
; Keys: 1..5 the screen, space or Enter the next one, C the colour (grey, red, green, blue alone), Esc ends;
; on screens 3 and 4 the arrow keys and PgUp / PgDn change the code.
;
; How to read it (turn the monitor's brightness up for the dark screens until black is just not black):
;   - everything passes (full range all the way, or a limited-range device fed what it expects): on screen 3 the
;     box blinks down to a few codes above 0, on screen 4 up to a few below 255, and on screens 1 and 2 the
;     patches form steps from the first few on.
;   - the device cuts below 16 (it expects 16..255 or 16..235 and gets 0..255): screen 1 is black up to patch 16,
;     on screen 3 the box stands still up to 16 and blinks from 17 on, however far the brightness is turned up.
;     On MiSTer: hdmi_limited=2 (or 1) in the ini.
;   - the device cuts above 235 (it expects 16..235): screen 2 is one white from 235 up, on screen 4 the box
;     stands still from 235 up. On MiSTer: hdmi_limited=1.
;   A monitor hides the lowest codes by itself when its brightness is low: a limit that moves with the brightness
;   control is the monitor's, one that stays is the device's.
; A blinking box needs no judging of shades: it blinks or it does not. The 256-colour modes cannot do this test,
; because the VGA's palette has 6 bits per colour (codes 0, 4, 8 ... after expansion); hence the 24-bit mode.
; On MiSTer's analog port the DAC decides how many of the 8 bits arrive (6 on an 18-bit board), but nothing is cut.
;
; nasm -f bin range.asm -o RANGE.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        cpu     386
        org     100h

start:  cld
        mov     si, 81h
        xor     bx, bx
.sk:    lodsb
        cmp     al, ' '
        je      .sk
.hx:    cmp     al, 13
        je      .pd
        cmp     al, ' '
        je      .pd
        sub     al, '0'
        cmp     al, 9
        jbe     .d
        and     al, 0DFh
        sub     al, 'A' - '0' - 10
.d:     and     ax, 0Fh
        shl     bx, 4
        or      bl, al
        lodsb
        jmp     .hx
.pd:    or      bx, bx
        jnz     .hm
        mov     bx, 112h
.hm:    mov     [mode], bx

        mov     ax, 1130h               ; the ROM's 8x16 font
        mov     bh, 6
        int     10h
        mov     [fontoff], bp
        mov     [fontseg], es
        push    ds
        pop     es

        mov     ax, 4F01h               ; mode information
        mov     cx, [mode]
        mov     di, modeinfo
        int     10h
        cmp     ax, 004Fh
        jne     nomode
        mov     al, [modeinfo+19h]      ; bits per pixel
        cmp     al, 24
        je      .bok
        cmp     al, 32
        je      .bok
        cmp     al, 16
        jne     nomode
        cmp     byte [modeinfo+21h], 5  ; 5:5:5 under the name of 16 bits: not this test's mode
        je      nomode
        mov     byte [hi16], 1
        mov     byte [chan], 2          ; green: the channel with 6 bits
        mov     byte [bdark], 4         ; the box's levels are green levels here
        mov     byte [bbright], 61
        mov     word [ldark], 1 + 16 * 256
        mov     word [lbright], 47 + 62 * 256
        mov     cl, [modeinfo+20h]
        mov     ch, [modeinfo+22h]
        mov     dl, [modeinfo+24h]
        cmp     cl, ch
        jne     .p16
        mov     cl, 11                  ; the BIOS left the positions out: 5:6:5 from the top
        mov     ch, 5
        xor     dl, dl
.p16:   mov     [rpos], cl
        mov     [gpos], ch
        mov     [bpos], dl
.bok:   shr     al, 3
        xor     ah, ah
        mov     [bypp], ax
        mov     ax, [modeinfo+10h]
        mov     [bpline], ax
        mov     ax, [modeinfo+12h]
        mov     [xres], ax
        cmp     ax, 640
        jb      nomode
        cmp     ax, 1024
        ja      nomode
        sub     ax, 640
        shr     ax, 1
        mov     [ox], ax
        mov     ax, [modeinfo+14h]
        mov     [yres], ax
        cmp     ax, 480
        jb      nomode
        sub     ax, 480
        shr     ax, 1
        mov     [oy], ax
        mov     cx, [modeinfo+4]        ; window granularity in KB
        mov     ax, 64
        or      cx, cx
        jz      .g1
        xor     dx, dx
        div     cx
        or      ax, ax
        jnz     .g2
.g1:    mov     ax, 1
.g2:    mov     [gmult], ax
        mov     al, [modeinfo+20h]      ; where red, green and blue sit in a pixel
        mov     ah, [modeinfo+22h]
        mov     dl, [modeinfo+24h]
        cmp     al, ah
        jne     .fp
        cmp     al, dl
        jne     .fp
        mov     al, 16                  ; the BIOS left them out: blue, green, red from the lowest byte
        mov     ah, 8
        xor     dl, dl
.fp:    shr     al, 3
        shr     ah, 3
        shr     dl, 3
        mov     [roff], al
        mov     [goff], ah
        mov     [boff], dl
        mov     ax, [modeinfo+8]        ; window A
        or      ax, ax
        jnz     .ws
        mov     ax, 0A000h
.ws:    mov     [winseg], ax

        mov     ax, 4F02h
        mov     bx, [mode]
        int     10h
        cmp     ax, 004Fh
        jne     nomode
        mov     word [bank], 0FFFFh

main:   call    draw
.lp:    call    waitvs
        cmp     byte [isblink], 0
        je      .k
        inc     byte [tick]
        cmp     byte [tick], 30
        jb      .k
        mov     byte [tick], 0
        xor     byte [phase], 1
        call    boxes
.k:     mov     ah, 1
        int     16h
        jz      .lp
        xor     ah, ah
        int     16h
        cmp     byte [isblink], 0
        je      .nb
        mov     bx, 1                   ; arrows and PgUp / PgDn: the code of the blinking box
        cmp     ah, 48h
        je      .step
        cmp     ah, 4Dh
        je      .step
        cmp     al, '+'
        je      .step
        mov     bx, 8
        cmp     ah, 49h
        je      .step
        mov     bx, -1
        cmp     ah, 50h
        je      .step
        cmp     ah, 4Bh
        je      .step
        cmp     al, '-'
        je      .step
        mov     bx, -8
        cmp     ah, 51h
        je      .step
.nb:    cmp     al, 27
        je      done
        cmp     al, ' '
        je      .next
        cmp     al, 13
        je      .next
        cmp     al, 'c'
        je      .col
        cmp     al, 'C'
        je      .col
        cmp     al, '1'
        jb      .lp
        cmp     al, '5'
        ja      .lp
        sub     al, '0'
        mov     [screen], al
        jmp     main
.next:  mov     al, [screen]
        inc     al
        cmp     al, 5
        jbe     .ns
        mov     al, 1
.ns:    mov     [screen], al
        jmp     main
.col:   mov     al, [chan]
        inc     al
        and     al, 3
        mov     [chan], al
        jmp     main
.step:  mov     si, [bvar]              ; the level of this screen's box, kept inside its limits
        movzx   ax, byte [si]
        add     ax, bx
        movzx   cx, byte [blo]
        cmp     ax, cx
        jge     .s1
        mov     ax, cx
.s1:    movzx   cx, byte [bhi]
        cmp     ax, cx
        jle     .s2
        mov     ax, cx
.s2:    mov     [si], al
        call    blabel
        call    boxes
        jmp     .lp

done:   mov     ax, 0003h
        int     10h
        mov     dx, m_mode
        call    puts
        mov     ax, [mode]
        call    puthex16
        mov     dx, m_res
        call    puts
        mov     ax, [xres]
        call    putdec
        mov     al, 'x'
        call    putc
        mov     ax, [yres]
        call    putdec
        mov     dx, m_bits
        call    puts
        mov     ax, [bypp]
        shl     ax, 3
        call    putdec
        mov     dx, m_rgb
        call    puts
        mov     al, [roff]
        add     al, '0'
        call    putc
        mov     al, ' '
        call    putc
        mov     al, [goff]
        add     al, '0'
        call    putc
        mov     al, ' '
        call    putc
        mov     al, [boff]
        add     al, '0'
        call    putc
        mov     dx, m_help
        call    puts
        mov     ax, 4C00h
        int     21h

nomode: mov     ax, 0003h
        int     10h
        mov     dx, m_nomode
        call    puts
        mov     ax, 4C01h
        int     21h

; ---------------------------------------------------------------------------------------------------------------
; the screens

draw:   mov     byte [isblink], 0
        mov     byte [tick], 0
        mov     byte [phase], 0
        mov     al, [screen]
        cmp     al, 2
        je      .s2
        cmp     al, 3
        je      .s3
        cmp     al, 4
        je      .s4
        cmp     al, 5
        je      .s5
        mov     byte [bgv], 0           ; 1: the dark end
        mov     byte [basev], 0
        mov     byte [tv], 56
        mov     si, t_dark
        call    head
        jmp     patches
.s2:    mov     byte [bgv], 255         ; 2: the bright end
        mov     byte [basev], 224
        mov     byte [tv], 80
        mov     si, t_bright
        call    head
        jmp     patches
.s3:    mov     byte [bgv], 0           ; 3: blinking against black
        mov     byte [tv], 56
        mov     word [bvar], bdark
        mov     ax, [ldark]
        mov     [blo], ax               ; blo and bhi
        mov     si, t_bdark
        call    head
        jmp     blink
.s4:    mov     byte [bgv], 255         ; 4: blinking against white
        mov     byte [tv], 80
        mov     word [bvar], bbright
        mov     ax, [lbright]
        mov     [blo], ax
        mov     si, t_bbright
        call    head
        jmp     blink
.s5:    mov     byte [bgv], 0           ; 5: the ramp
        mov     byte [tv], 112
        mov     si, t_ramp
        call    head
        jmp     ramp

; clear to the background, the title (si) and the line with the mode, the colour and the keys
head:   push    si
        push    word [ox]
        push    word [oy]
        mov     word [ox], 0
        mov     word [oy], 0
        mov     word [rx], 0
        mov     word [ry], 0
        mov     ax, [xres]
        mov     [rw], ax
        mov     ax, [yres]
        mov     [rh], ax
        mov     al, [bgv]
        call    fillrect
        pop     word [oy]
        pop     word [ox]
        pop     si
        mov     word [tx], 16
        mov     word [ty], 6
        call    drawstr
        mov     word [tx], 16
        mov     word [ty], 26
        mov     si, t_col
        call    drawstr
        movzx   bx, byte [chan]
        shl     bx, 1
        mov     si, [cnames+bx]
        call    drawstr
        cmp     byte [hi16], 0
        je      .k
        mov     si, t_16
        call    drawstr
.k:     mov     si, t_keys
        call    drawstr
        ret

; 32 patches, 8 in a row: codes basev .. basev + 31, the number under each
patches:
        xor     cx, cx
.p:     push    cx
        mov     ax, cx
        and     ax, 7
        mov     bx, 76
        mul     bx
        add     ax, 16
        mov     [rx], ax
        mov     [tx], ax
        add     word [tx], 20
        mov     ax, cx
        shr     ax, 3
        mov     bx, 104
        mul     bx
        add     ax, 56
        mov     [ry], ax
        mov     [ty], ax
        add     word [ty], 70
        mov     word [rw], 64
        mov     word [rh], 68
        mov     al, cl
        cmp     byte [hi16], 0
        jne     .h
        add     al, [basev]
        jmp     .go
.h:     cmp     byte [basev], 0         ; 16 bits: the green levels 0..31 or 32..63 as the codes they become
        je      .h1
        add     al, 32
.h1:    mov     ah, al
        shl     al, 2
        shr     ah, 4
        or      al, ah
.go:    push    ax
        call    fillrect
        pop     ax
        xor     ah, ah
        call    drawnum
        pop     cx
        inc     cx
        cmp     cx, 32
        jb      .p
        ret

; one box that flips between the background and the code shown under it, and the mark in the corner
blink:  mov     byte [isblink], 1
        call    blabel
        ; fall into the box of phase 0

boxes:  mov     word [rx], 200
        mov     word [ry], 130
        mov     word [rw], 240
        mov     word [rh], 200
        mov     al, [bgv]
        cmp     byte [phase], 0
        je      .v
        call    bcode
.v:     call    fillrect
        mov     word [rx], 628          ; the mark: 8 x 8 dots in the corner, grey in one half, the background in the other
        mov     word [ry], 468
        mov     word [rw], 8
        mov     word [rh], 8
        mov     al, [bgv]
        cmp     byte [phase], 0
        je      .m
        mov     al, 128
.m:     push    word [chan]
        mov     byte [chan], 0
        call    fillrect
        pop     word [chan]
        ret

; al = the code of the blinking box: the level itself, or in 16 bits the green level as the code it becomes
bcode:  mov     si, [bvar]
        mov     al, [si]
        cmp     byte [hi16], 0
        je      .r
        mov     ah, al
        shl     al, 2
        shr     ah, 4
        or      al, ah
.r:     ret

; the code under the box: wipe the old number, write the new one
blabel: mov     word [rx], 296
        mov     word [ry], 344
        mov     word [rw], 48
        mov     word [rh], 16
        mov     al, [bgv]
        call    fillrect
        mov     word [tx], 308
        mov     word [ty], 344
        call    bcode
        xor     ah, ah
        jmp     drawnum

; all 256 codes, two pixels each, 200 lines high; marks and numbers at 0, 16, 128, 235, 255
ramp:   push    es
        push    ds
        pop     es
        mov     di, rowbuf
        xor     cx, cx
.r:     mov     al, cl
        call    enc
        mov     dx, 2
.t:     mov     si, pxb
        push    cx
        mov     cx, [bypp]
        rep movsb
        pop     cx
        dec     dx
        jnz     .t
        inc     cx
        cmp     cx, 256
        jb      .r
        pop     es
        mov     word [rx], 64
        mov     word [ry], 140
        mov     word [rw], 512
        mov     word [rh], 200
        call    blit
        mov     si, marks
.m:     lodsb
        cmp     al, 1                   ; the list ends with 1
        je      .e
        push    si
        xor     ah, ah
        push    ax
        shl     ax, 1
        add     ax, 64
        mov     [rx], ax
        mov     [tx], ax
        sub     word [tx], 8
        mov     word [ry], 344
        mov     word [rw], 2
        mov     word [rh], 10
        mov     al, 160
        push    word [chan]
        mov     byte [chan], 0
        call    fillrect
        pop     word [chan]
        mov     word [ty], 358
        pop     ax
        call    drawnum
        pop     si
        jmp     .m
.e:     ret

; ---------------------------------------------------------------------------------------------------------------
; drawing

; al = code -> pxb: the bytes of one pixel in the colour chosen (grey: all three, else one channel)
enc:    cmp     byte [hi16], 0
        jne     enc16
        push    bx
        mov     dword [pxb], 0
        cmp     byte [chan], 0
        je      .r
        cmp     byte [chan], 1
        jne     .g
.r:     movzx   bx, byte [roff]
        mov     [pxb+bx], al
.g:     cmp     byte [chan], 0
        je      .g1
        cmp     byte [chan], 2
        jne     .b
.g1:    movzx   bx, byte [goff]
        mov     [pxb+bx], al
.b:     cmp     byte [chan], 0
        je      .b1
        cmp     byte [chan], 3
        jne     .x
.b1:    movzx   bx, byte [boff]
        mov     [pxb+bx], al
.x:     pop     bx
        ret

; the same for a 16-bit pixel: 5 bits of red and blue, 6 of green, the top bits of the code
enc16:  push    bx
        push    cx
        push    dx
        xor     dx, dx
        mov     bl, al
        cmp     byte [chan], 0
        je      .r
        cmp     byte [chan], 1
        jne     .g
.r:     movzx   ax, bl
        shr     ax, 3
        mov     cl, [rpos]
        shl     ax, cl
        or      dx, ax
.g:     cmp     byte [chan], 0
        je      .g1
        cmp     byte [chan], 2
        jne     .b
.g1:    movzx   ax, bl
        shr     ax, 2
        mov     cl, [gpos]
        shl     ax, cl
        or      dx, ax
.b:     cmp     byte [chan], 0
        je      .b1
        cmp     byte [chan], 3
        jne     .x
.b1:    movzx   ax, bl
        shr     ax, 3
        mov     cl, [bpos]
        shl     ax, cl
        or      dx, ax
.x:     mov     [pxb], dx
        mov     word [pxb+2], 0
        pop     dx
        pop     cx
        pop     bx
        ret

; a rectangle of the code in al: rx, ry, rw, rh (in the 640x480 layout, centred in a larger mode)
fillrect:
        call    enc
        push    es
        push    ds
        pop     es
        mov     di, rowbuf
        mov     cx, [rw]
.p:     mov     si, pxb
        push    cx
        mov     cx, [bypp]
        rep movsb
        pop     cx
        loop    .p
        pop     es
        ; fall into blit

; rh lines of rw pixels from rowbuf to (rx, ry), through the 64 KB window
blit:   push    es
        mov     es, [winseg]
        movzx   eax, word [ry]
        add     ax, [oy]
        movzx   ecx, word [bpline]
        imul    eax, ecx
        movzx   edx, word [rx]
        add     dx, [ox]
        movzx   ecx, word [bypp]
        imul    edx, ecx
        add     eax, edx
        mov     [addr], eax
        mov     ax, [rw]
        mul     word [bypp]
        mov     [nbytes], ax
        mov     cx, [rh]
.row:   push    cx
        mov     eax, [addr]
        mov     edx, eax
        shr     edx, 16
        call    setbank
        mov     di, ax
        mov     si, rowbuf
        mov     cx, [nbytes]
        mov     bx, di
        neg     bx                      ; bytes to the end of the window (0 = all of it)
        jz      .all
        cmp     bx, cx
        jae     .all
        push    cx                      ; the line crosses into the next bank
        mov     cx, bx
        rep movsb
        pop     cx
        sub     cx, bx
        inc     dx
        call    setbank
        xor     di, di
.all:   rep movsb
        movzx   eax, word [bpline]
        add     [addr], eax
        pop     cx
        loop    .row
        pop     es
        ret

; make dx the bank of the window (64 KB units)
setbank:
        cmp     dx, [bank]
        je      .r
        mov     [bank], dx
        pusha
        mov     ax, dx
        mul     word [gmult]
        mov     dx, ax
        mov     ax, 4F05h
        xor     bx, bx
        int     10h
        popa
.r:     ret

; the string at si (zero ends it) at tx, ty in the code tv, always grey; tx moves on
drawstr:
        push    word [chan]
        mov     byte [chan], 0
.c:     lodsb
        or      al, al
        jz      .e
        push    si
        call    drawchar
        pop     si
        add     word [tx], 8
        jmp     .c
.e:     pop     word [chan]
        ret

; ax in decimal at tx, ty
drawnum:
        mov     di, numbuf + 5
        mov     byte [di], 0
        mov     bx, 10
.d:     xor     dx, dx
        div     bx
        add     dl, '0'
        dec     di
        mov     [di], dl
        or      ax, ax
        jnz     .d
        mov     si, di
        jmp     drawstr

; the character al at tx, ty: 8x16 from the ROM font
drawchar:
        push    es
        xor     ah, ah
        shl     ax, 4
        les     bx, [fontoff]
        add     bx, ax
        xor     dx, dx                  ; line of the character
.r:     mov     ah, [es:bx]
        inc     bx
        xor     cx, cx                  ; column
.b:     shl     ah, 1
        jnc     .n
        push    ax
        push    bx
        push    cx
        push    dx
        push    es
        mov     ax, [tx]
        add     ax, cx
        mov     [rx], ax
        mov     ax, [ty]
        add     ax, dx
        mov     [ry], ax
        mov     word [rw], 1
        mov     word [rh], 1
        mov     al, [tv]
        call    fillrect
        pop     es
        pop     dx
        pop     cx
        pop     bx
        pop     ax
.n:     inc     cx
        cmp     cx, 8
        jb      .b
        inc     dx
        cmp     dx, 16
        jb      .r
        pop     es
        ret

waitvs: mov     dx, 3DAh
.a:     in      al, dx
        test    al, 8
        jnz     .a
.b:     in      al, dx
        test    al, 8
        jz      .b
        ret

; ---------------------------------------------------------------------------------------------------------------
; text output through DOS

puthex16:
        push    ax
        mov     al, ah
        call    puthex
        pop     ax
puthex: push    ax
        shr     al, 4
        call    .nib
        pop     ax
.nib:   and     al, 0Fh
        add     al, '0'
        cmp     al, '9'
        jbe     putc
        add     al, 7
putc:   mov     dl, al
        mov     ah, 2
        int     21h
        ret

puts:   mov     ah, 9
        int     21h
        ret

putdec: mov     di, numbuf + 5
        mov     byte [di], '$'
        mov     bx, 10
.d:     xor     dx, dx
        div     bx
        add     dl, '0'
        dec     di
        mov     [di], dl
        or      ax, ax
        jnz     .d
        mov     dx, di
        jmp     puts

; ---------------------------------------------------------------------------------------------------------------

screen  db      1
chan    db      0, 0                    ; 0 grey, 1 red, 2 green, 3 blue (a word on the stack)
isblink db      0
tick    db      0
phase   db      0
bgv     db      0
basev   db      0
tv      db      112
bvar    dw      bdark                   ; the level of the blinking box on this screen
blo     db      1                       ; its limits (set from ldark / lbright)
bhi     db      64
bdark   db      16                      ; dark screen: 1..64 (16 bits: green levels 1..16 = codes 4..65)
bbright db      247                     ; bright screen: 191..254 (16 bits: green levels 47..62 = codes 190..251)
ldark   db      1, 64
lbright db      191, 254
hi16    db      0
rpos    db      11
gpos    db      5
bpos    db      0
marks   db      0, 16, 128, 235, 255, 1

t_dark  db      'DARK END: the lowest codes on black (0). Where do the steps begin?', 0
t_bright db     'BRIGHT END: the highest codes on white (255). Where do the steps end?', 0
t_bdark db      'BLINK, DARK: the box flips between 0 and the code under it. Arrows change it.', 0
t_bbright db    'BLINK, BRIGHT: the box flips between 255 and the code under it. Arrows change it.', 0
t_ramp  db      'RAMP: every code from 0 to 255, two pixels each', 0
t_col   db      'RANGE  colour: ', 0
t_keys  db      '   keys: 1-5 screen, space next, C colour, Esc end', 0
t_16    db      ' 16 bit', 0
cnames  dw      c_grey, c_red, c_green, c_blue
c_grey  db      'grey ', 0
c_red   db      'red  ', 0
c_green db      'green', 0
c_blue  db      'blue ', 0

m_mode  db      'RANGE: mode $'
m_res   db      'h, $'
m_bits  db      ', $'
m_rgb   db      ' bits per pixel, red green blue in bytes $'
m_help  db      13, 10
        db      'Reading it (brightness up on the dark screens until black is just not black):', 13, 10
        db      '  all passes:       screen 3 blinks down to a few codes, screen 4 up to a few below 255', 13, 10
        db      '  cut below 16:     screen 3 stands still up to 16 at any brightness; screen 1 black to 16', 13, 10
        db      '  cut above 235:    screen 4 stands still from 235 up; screen 2 one white from 235', 13, 10
        db      "A limit that moves with the monitor's brightness control is the monitor's own.", 13, 10
        db      'MiSTer direct video: hdmi_limited=0 sends 0..255, =1 16..235, =2 16..255.', 13, 10, '$'
m_nomode db     'RANGE [hexmode]: needs a VBE mode with 24 or 32 bits per pixel, or 16 (5:6:5), 640x480 to', 13, 10
        db      '1024 wide. Default 112 = 640x480 in 24 bits; RANGE 111 = the same in 16 bits.', 13, 10, '$'

mode    dw      0
bypp    dw      3
bpline  dw      0
xres    dw      0
yres    dw      0
ox      dw      0
oy      dw      0
gmult   dw      1
winseg  dw      0A000h
bank    dw      0FFFFh
roff    db      2
goff    db      1
boff    db      0
fontoff dw      0
fontseg dw      0
rx      dw      0
ry      dw      0
rw      dw      0
rh      dw      0
tx      dw      0
ty      dw      0
addr    dd      0
nbytes  dw      0
pxb     dd      0
numbuf  times 8 db 0

modeinfo: times 256 db 0
rowbuf: times 4100 db 0
