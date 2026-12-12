; DOTMODE.COM <hexmode> [frames [S|X|XS|V|H]] - set a video mode (VBE 4F02, standard numbers below 100h work
; too), draw a white frame on the picture's edges with a cross through its middle and a ruler of
; single columns 3 apart inside the left and right edges (mode 13h and
; the VBE modes with 8, 16, 24 or 32 bits per pixel, through the window of VBE 4F05; the standard
; planar and CGA modes 4, 5, 6, 0Dh, 0Eh, 10h, 11h, 12h through the BIOS's write pixel; other planar
; modes stay blank), wait 100 vertical retraces (about 1.5 s; or the decimal count given, e.g. 400 for a
; camera shot of the CRT in the mode), read the dot-clock status ports 2D8h/2D9h while the mode
; is on, return to text mode and print them. With S after the count the picture is a pixel counter
; instead of the frame: 16 bars whose ends step one pixel a bar at both edges (see stairs).
; X after the count (with mode 13) makes it Mode X, 320x240 unchained at 60 Hz, XS that mode's staircase.
; V after the count (with mode 105) gives the mode VESA's timing in place of the VGA BIOS's: 1344 dots a line
; and 806 lines a frame, the syncs where VESA has them (see retime); H only the line of 1344 dots. Either goes
; together with S (VS, HS). What the CRTC says before and after is printed at the end.
; Any key ends the wait before the count is up. On this fork (release 14 and later) it shows which
; clock family the PLL settled on in that mode, whether the output stage re-centred, and on the
; CRT where the picture's edges are.
;   2D8h: bit 0 PLL locked, bit 1 enable follows the PLL, bits 4:2 family (0 25.175, 1 28.322,
;         2 32.5, 3 35.9, 4 65 MHz, 5 24bpp), bit 5 slaved now, bit 6 reprogramming, bit 7 output stage runs
;   2D9h: output-stage re-centring count
; nasm -f bin dotmode.asm -o DOTMODE.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        cpu     386
        org     100h

start:  mov     si, 81h
.skip:  lodsb
        cmp     al, ' '
        je      .skip
        cmp     al, 13
        je      usage
        xor     bx, bx                  ; parse hex into bx
.hex:   cmp     al, 13
        je      .go
        cmp     al, ' '
        je      .frames
        sub     al, '0'
        cmp     al, 9
        jbe     .d
        and     al, 0DFh                ; letters
        sub     al, 'A' - '0' - 10
.d:     and     ax, 0Fh
        shl     bx, 4
        or      bl, al
        lodsb
        jmp     .hex
.frames:                                ; optional second argument: retraces to stay in the mode (decimal)
        lodsb
        cmp     al, ' '
        je      .frames
        xor     di, di
.dec:   cmp     al, '0'
        jb      .fdone
        cmp     al, '9'
        ja      .fdone
        sub     al, '0'
        xor     ah, ah
        mov     cx, ax
        mov     ax, di
        mov     dx, 10
        mul     dx
        add     ax, cx
        mov     di, ax
        lodsb
        jmp     .dec
.fdone: test    di, di
        jz      .opt
        mov     [frames], di
.opt:   cmp     al, 13                  ; optional letters after the count, in any order, up to the line's end:
        je      .go
        and     al, 0DFh
        cmp     al, 'X'                 ; X: Mode X (320x240, unchained), set up from mode 13h
        jne     .o2
        mov     byte [modex], 1
.o2:    cmp     al, 'S'                 ; S: the staircase instead of the frame
        jne     .o3
        mov     byte [stair], 1
.o3:    cmp     al, 'H'                 ; H: mode 105 with VESA's line length
        jne     .o4
        mov     byte [vesa], 1
.o4:    cmp     al, 'V'                 ; V: mode 105 with VESA's whole timing
        jne     .o5
        mov     byte [vesa], 2
.o5:    lodsb
        jmp     .opt

.go:    mov     [mode], bx
        mov     dx, 2D8h                ; status before the switch
        in      al, dx
        mov     [before], al
        ; the picture's geometry for the frame: mode 13h is known, a VBE mode reports it (4F01)
        cmp     bx, 13h
        jne     .vbe
        mov     word [xres], 320
        mov     word [yres], 200
        mov     word [bpline], 320
        mov     word [bypp], 1
        mov     word [gmult], 1
        mov     byte [pixval], 15
        mov     byte [draw], 1
        jmp     .set
.vbe:   cmp     bx, 100h
        jae     .vbe2
        mov     si, stdtab              ; a standard planar or CGA mode: the BIOS writes the pixels (INT 10h AH=0Ch)
.st:    lodsw
        test    ax, ax
        jz      .set                    ; not in the table (a text mode): nothing drawn
        cmp     ax, bx
        je      .sf
        add     si, 6
        jmp     .st
.sf:    lodsw
        mov     [xres], ax
        lodsw
        mov     [yres], ax
        lodsw
        mov     [pixval], al
        mov     byte [bios], 1
        mov     byte [draw], 1
        jmp     .set
.vbe2:
        mov     ax, 4F01h
        mov     cx, bx
        mov     di, modeinfo
        int     10h
        cmp     ax, 004Fh
        jne     .set
        mov     al, [modeinfo+19h]      ; bits per pixel
        cmp     al, 8
        jb      .set                    ; planar: nothing drawn
        add     al, 7
        shr     al, 3
        xor     ah, ah
        mov     [bypp], ax
        mov     ax, [modeinfo+10h]      ; bytes per scan line
        mov     [bpline], ax
        mov     ax, [modeinfo+12h]
        mov     [xres], ax
        mov     ax, [modeinfo+14h]
        mov     [yres], ax
        mov     ax, [modeinfo+04h]      ; window granularity in KB: 4F05 positions per 64 KB
        test    ax, ax
        jz      .g64
        cmp     ax, 64
        ja      .g64
        mov     cx, ax
        mov     ax, 64
        xor     dx, dx
        div     cx
        mov     [gmult], ax
        jmp     .pv
.g64:   mov     word [gmult], 1
.pv:    mov     byte [pixval], 0FFh     ; white in the packed formats
        cmp     word [bypp], 1
        jne     .dr
        mov     byte [pixval], 15       ; palette index 15: white
.dr:    mov     byte [draw], 1
.set:   mov     ax, 4F02h               ; set the mode
        mov     bx, [mode]
        int     10h
        mov     [vbe], ax
        cmp     byte [modex], 0
        je      .nmx
        call    mxinit
.nmx:   cmp     byte [vesa], 0
        je      .nvt
        cmp     word [mode], 105h
        jne     .nvt
        call    retime
        mov     byte [retimed], 1
.nvt:   cmp     byte [draw], 0
        je      .hold
        cmp     byte [stair], 0
        jne     .st2
        call    frame
        jmp     .hold
.st2:   call    stairs
.hold:  mov     cx, [frames]            ; 100 frames unless told otherwise; any key ends the wait
.wait:  call    waitvs
        mov     ah, 1
        int     16h
        jnz     .key
        loop    .wait
        jmp     .held
.key:   xor     ah, ah
        int     16h
.held:
        mov     dx, 2D8h
        in      al, dx
        mov     [during], al
        mov     dx, 2D9h
        in      al, dx
        mov     [resync], al
        mov     dx, 2DAh                ; the PLL's C0 register read back at DPRIO 00h and 11h
        in      al, dx
        mov     [c0a], al
        inc     dx
        in      al, dx
        mov     [c0a+1], al
        inc     dx
        in      al, dx
        mov     [c0b], al
        inc     dx
        in      al, dx
        mov     [c0b+1], al
        mov     ax, 0003h               ; back to text
        int     10h
        mov     cx, 20
.wait2: call    waitvs
        loop    .wait2
        mov     dx, 2D8h
        in      al, dx
        mov     [after], al

        mov     dx, m_mode
        call    puts
        mov     ax, [mode]
        call    puthex16
        mov     dx, m_vbe
        call    puts
        mov     ax, [vbe]
        call    puthex16
        cmp     byte [draw], 0
        je      .nogeo
        mov     dx, m_geo
        call    puts
        mov     ax, [xres]
        call    puthex16
        mov     al, 'x'
        call    putc
        mov     ax, [yres]
        call    puthex16
        mov     dx, m_bpl
        call    puts
        mov     ax, [bpline]
        call    puthex16
.nogeo: mov     dx, m_before
        call    puts
        mov     al, [before]
        call    putstat
        mov     dx, m_during
        call    puts
        mov     al, [during]
        call    putstat
        mov     dx, m_resync
        call    puts
        mov     al, [resync]
        call    puthex
        mov     dx, m_c0a
        call    puts
        mov     ax, [c0a]
        call    puthex16
        mov     dx, m_c0b
        call    puts
        mov     ax, [c0b]
        call    puthex16
        mov     dx, m_after
        call    puts
        mov     al, [after]
        call    putstat
        cmp     byte [retimed], 0
        je      .nort
        mov     dx, m_rt1               ; what the CRTC said before and after retime
        call    puts
        mov     ax, [tim_old]
        call    putdec
        mov     dx, m_to
        call    puts
        mov     ax, [tim_new]
        call    putdec
        mov     dx, m_rt2
        call    puts
        mov     ax, [tim_old+2]
        call    putdec
        mov     dx, m_to
        call    puts
        mov     ax, [tim_new+2]
        call    putdec
        mov     dx, m_rt3
        call    puts
        mov     ax, [tim_old+4]
        call    putdec
        mov     dx, m_to
        call    puts
        mov     ax, [tim_new+4]
        call    putdec
        mov     dx, m_rt4
        call    puts
        mov     ax, [tim_old+6]
        call    putdec
        mov     dx, m_to
        call    puts
        mov     ax, [tim_new+6]
        call    putdec
.nort:  mov     dx, m_crlf
        call    puts
        int     20h

usage:  mov     dx, m_usage
        call    puts
        int     20h

; a white frame on the picture's edges and a cross through its middle
frame:  mov     ax, 0A000h
        mov     es, ax
        mov     word [bank], 0FFFFh
        xor     cx, cx                  ; x along the top, middle and bottom rows
.row:   mov     ax, cx
        xor     dx, dx
        call    pixel
        mov     ax, cx
        mov     dx, [yres]
        shr     dx, 1
        call    pixel
        mov     ax, cx
        mov     dx, [yres]
        dec     dx
        call    pixel
        inc     cx
        cmp     cx, [xres]
        jb      .row
        xor     cx, cx                  ; y along the left, middle and right columns, plus a ruler of single
.col:   xor     ax, ax                  ; columns 3 apart inside both edges (x = 0, 3, 6, 9 and xres-1, -4, -7, -10)
        mov     dx, cx
        call    pixel
        mov     ax, 3
        mov     dx, cx
        call    pixel
        mov     ax, 6
        mov     dx, cx
        call    pixel
        mov     ax, 9
        mov     dx, cx
        call    pixel
        mov     ax, [xres]
        shr     ax, 1
        mov     dx, cx
        call    pixel
        mov     ax, [xres]
        dec     ax
        mov     dx, cx
        call    pixel
        mov     ax, [xres]
        sub     ax, 4
        mov     dx, cx
        call    pixel
        mov     ax, [xres]
        sub     ax, 7
        mov     dx, cx
        call    pixel
        mov     ax, [xres]
        sub     ax, 10
        mov     dx, cx
        call    pixel
        inc     cx
        cmp     cx, [yres]
        jb      .col
        ret

; A pixel counter for the picture's left and right edge: 16 horizontal bars, each 32 pixels long and 6 rows
; high, 11 rows apart. Bar k (0 at the top) starts at column k on the left and ends at column xres-1-k on the
; right, so the bars' ends make a staircase of one pixel a step. On a display that cuts n columns off an edge,
; the top n+1 bars end on one vertical line there; where nothing is cut, every step shows.
stairs: mov     ax, 0A000h
        mov     es, ax
        mov     word [bank], 0FFFFh
        xor     bp, bp                  ; k
.bar:   mov     word [srow], 0
.r:     xor     cx, cx                  ; i along the bar
.i:     mov     ax, bp
        add     ax, cx
        call    .y
        call    pixel
        mov     ax, [xres]
        dec     ax
        sub     ax, bp
        sub     ax, cx
        call    .y
        call    pixel
        inc     cx
        cmp     cx, 32
        jb      .i
        inc     word [srow]
        cmp     word [srow], 6
        jb      .r
        inc     bp
        cmp     bp, 16
        jb      .bar
        ret
.y:     push    ax                      ; dx = 12 + 11 * k + row
        mov     ax, bp
        mov     dx, 11
        mul     dx
        add     ax, 12
        add     ax, [srow]
        mov     dx, ax
        pop     ax
        ret

; Mode X from mode 13h, the way programs set it up (Abrash): unchained planes, the 480-line vertical
; timing with every line doubled, 320x240 at 60 Hz. The horizontal registers stay the BIOS's.
mxinit: mov     dx, 3C4h
        mov     ax, 0604h               ; unchain
        out     dx, ax
        mov     ax, 0100h               ; synchronous reset while the clock is changed
        out     dx, ax
        mov     dx, 3C2h
        mov     al, 0E3h                ; 25.175 MHz, the 480-line sync polarities
        out     dx, al
        mov     dx, 3C4h
        mov     ax, 0300h
        out     dx, ax
        mov     dx, 3D4h
        mov     al, 11h                 ; CRTC 0..7 unprotected
        out     dx, al
        inc     dx
        in      al, dx
        and     al, 7Fh
        out     dx, al
        dec     dx
        mov     si, mxcrtc
        mov     cx, 10
.c:     lodsw
        out     dx, ax
        loop    .c
        mov     dx, 3C4h                ; all four planes: clear the picture
        mov     ax, 0F02h
        out     dx, ax
        mov     ax, 0A000h
        mov     es, ax
        xor     di, di
        xor     ax, ax
        mov     cx, 8000h
        rep     stosw
        mov     word [xres], 320
        mov     word [yres], 240
        ret
mxcrtc  dw 0D06h, 3E07h, 4109h, 0EA10h, 0AC11h, 0DF12h, 0014h, 0E715h, 0616h, 0E317h

; Mode 105h (1024x768) with VESA's timing in place of the VGA BIOS's, made by moving the CRTC values the BIOS
; left behind. A character is 8 dots in this mode.
;   H and V: a line of 1344 dots where the BIOS has 1328: horizontal total and blanking end 2 characters later
;   V only:  horizontal front porch 24 dots where the BIOS has 48: sync start and end 3 characters earlier
;            a frame of 806 lines where the BIOS has 808: vertical total and blanking end 2 lines earlier
;            vertical front porch 3 and sync 6 lines where the BIOS has 8 and 2: sync start 5 lines earlier,
;            its end 6 lines after its start
; The sync width (136 dots) and both polarities are VESA's already. Dot clock as the mode has it (65 MHz).
retime: mov     di, tim_old
        call    rdtim
        mov     al, 11h                 ; CRTC 0..7 unprotected; 11h is put back at the end
        call    crd
        mov     [c11], al
        mov     ah, al
        and     ah, 7Fh
        mov     al, 11h
        call    cwr
        mov     al, 0                   ; horizontal total + 2
        call    crd
        add     al, 2
        mov     ah, al
        mov     al, 0
        call    cwr
        mov     al, 3                   ; horizontal blanking end + 2: six bits, five in 03h, the top one in bit 7 of 05h
        call    crd
        mov     bl, al                  ; bl = 03h
        mov     al, 5
        call    crd
        mov     bh, al                  ; bh = 05h
        mov     al, bl
        and     al, 1Fh
        test    bh, 80h
        jz      .b1
        or      al, 20h
.b1:    add     al, 2
        and     al, 3Fh
        and     bl, 0E0h
        and     bh, 7Fh
        test    al, 20h
        jz      .b2
        or      bh, 80h
.b2:    and     al, 1Fh
        or      bl, al
        cmp     byte [vesa], 2
        jne     .hw
        mov     al, 4                   ; horizontal sync start - 3
        call    crd
        sub     al, 3
        mov     ah, al
        mov     al, 4
        call    cwr
        mov     al, bh                  ; horizontal sync end - 3: five bits in 05h
        and     al, 1Fh
        sub     al, 3
        and     al, 1Fh
        and     bh, 0E0h
        or      bh, al
.hw:    mov     ah, bl
        mov     al, 3
        call    cwr
        mov     ah, bh
        mov     al, 5
        call    cwr
        cmp     byte [vesa], 2
        jne     .done
        mov     al, 7                   ; vertical total and sync start are ten bits, the top two of each in 07h
        call    crd
        mov     bh, al                  ; bh = 07h
        mov     al, 6
        call    crd
        mov     cl, al                  ; cx = vertical total
        xor     ch, ch
        test    bh, 01h
        jz      .t1
        or      ch, 1
.t1:    test    bh, 20h
        jz      .t2
        or      ch, 2
.t2:    sub     cx, 2                   ; vertical total - 2
        mov     al, 10h
        call    crd
        xor     ah, ah
        mov     si, ax                  ; si = vertical sync start
        test    bh, 04h
        jz      .s1
        or      si, 100h
.s1:    test    bh, 80h
        jz      .s2
        or      si, 200h
.s2:    sub     si, 5                   ; vertical sync start - 5
        and     bh, 5Ah                 ; 07h: bits 0 and 5 from the total, bits 2 and 7 from the sync start
        test    ch, 1
        jz      .u1
        or      bh, 01h
.u1:    test    ch, 2
        jz      .u2
        or      bh, 20h
.u2:    test    si, 100h
        jz      .u3
        or      bh, 04h
.u3:    test    si, 200h
        jz      .u4
        or      bh, 80h
.u4:    mov     ah, cl
        mov     al, 6
        call    cwr
        mov     ah, bh
        mov     al, 7
        call    cwr
        mov     ax, si
        mov     ah, al
        mov     al, 10h
        call    cwr
        mov     al, 16h                 ; vertical blanking end - 2
        call    crd
        sub     al, 2
        mov     ah, al
        mov     al, 16h
        call    cwr
        mov     ax, si                  ; vertical sync end: four bits in 11h, 6 lines after the start
        add     al, 6
        and     al, 0Fh
        mov     ah, [c11]
        and     ah, 0F0h
        or      ah, al
        mov     [c11], ah
.done:  mov     ah, [c11]               ; 11h back, with its protect bit as the BIOS had it
        mov     al, 11h
        call    cwr
        mov     di, tim_new
        call    rdtim
        ret

; the timing as the CRTC has it, four words at di: dots in a line, the dot the horizontal sync starts at,
; lines in a frame, the line the vertical sync starts at
rdtim:  mov     al, 0
        call    crd
        xor     ah, ah
        add     ax, 5
        shl     ax, 3
        mov     [di], ax
        mov     al, 4
        call    crd
        xor     ah, ah
        shl     ax, 3
        mov     [di+2], ax
        mov     al, 7
        call    crd
        mov     bh, al
        mov     al, 6
        call    crd
        xor     ah, ah
        test    bh, 01h
        jz      .a
        or      ah, 1
.a:     test    bh, 20h
        jz      .b
        or      ah, 2
.b:     add     ax, 2
        mov     [di+4], ax
        mov     al, 10h
        call    crd
        xor     ah, ah
        test    bh, 04h
        jz      .c
        or      ah, 1
.c:     test    bh, 80h
        jz      .d
        or      ah, 2
.d:     mov     [di+6], ax
        ret

crd:    push    dx                      ; CRTC register al -> al
        mov     dx, 3D4h
        out     dx, al
        inc     dx
        in      al, dx
        pop     dx
        ret
cwr:    push    dx                      ; CRTC register al = ah
        mov     dx, 3D4h
        out     dx, ax
        pop     dx
        ret

; pixel at x = ax, y = dx: bypp bytes of pixval at y * bpl + x * bypp
pixel:  cmp     byte [modex], 0
        je      .nox
        push    bx                      ; Mode X: plane x & 3 through the map mask, byte y * 80 + x / 4
        push    cx
        push    dx
        mov     bx, ax
        mov     cx, ax
        and     cl, 3
        mov     ax, 0102h
        shl     ah, cl
        mov     cx, dx
        mov     dx, 3C4h
        out     dx, ax
        mov     ax, cx
        mov     dx, 80
        mul     dx
        shr     bx, 2
        add     bx, ax
        mov     al, [pixval]
        mov     [es:bx], al
        pop     dx
        pop     cx
        pop     bx
        ret
.nox:   cmp     byte [bios], 0
        je      .mem
        push    bx
        push    cx
        mov     cx, ax                  ; the BIOS's write pixel: al colour, bh page, cx x, dx y
        mov     ah, 0Ch
        mov     al, [pixval]
        xor     bh, bh
        int     10h
        pop     cx
        pop     bx
        ret
.mem:   push    cx
        movzx   eax, ax
        movzx   ecx, word [bypp]
        imul    eax, ecx
        movzx   edx, dx
        movzx   ecx, word [bpline]
        imul    edx, ecx
        add     eax, edx
        mov     cx, [bypp]
.nb:    call    putbyte
        inc     eax
        loop    .nb
        pop     cx
        ret

; one byte of pixval at the linear address eax: 64 KB bank = eax >> 16 through the VBE window
putbyte:
        push    eax
        push    edx
        mov     edx, eax
        shr     edx, 16
        cmp     dx, [bank]
        je      .wr
        mov     [bank], dx
        push    eax
        push    bx
        mov     ax, dx
        mul     word [gmult]            ; window position in granules
        mov     dx, ax
        mov     ax, 4F05h
        xor     bx, bx
        int     10h
        pop     bx
        pop     eax
.wr:    mov     di, ax
        mov     al, [pixval]
        mov     [es:di], al
        pop     edx
        pop     eax
        ret

; print a status byte: hex, then family and flags
putstat:
        push    ax
        call    puthex
        mov     dx, m_fam
        call    puts
        pop     ax
        push    ax
        shr     al, 2
        and     al, 7
        add     al, '0'
        call    putc
        pop     ax
        push    ax
        test    al, 1
        jz      .nl
        mov     dx, m_lock
        call    puts
.nl:    pop     ax
        push    ax
        test    al, 20h
        jz      .ns
        mov     dx, m_slv
        call    puts
.ns:    pop     ax
        push    ax
        test    al, 40h
        jz      .nb
        mov     dx, m_busy
        call    puts
.nb:    pop     ax
        test    al, 80h
        jz      .no
        mov     dx, m_out
        call    puts
.no:    ret

waitvs: mov     dx, 3DAh
.a:     in      al, dx
        test    al, 8
        jnz     .a
.b:     in      al, dx
        test    al, 8
        jz      .b
        ret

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
putdec: push    bx                      ; ax in decimal
        push    cx
        push    dx
        mov     bx, 10
        xor     cx, cx
.d:     xor     dx, dx
        div     bx
        push    dx
        inc     cx
        test    ax, ax
        jnz     .d
.p:     pop     ax
        add     al, '0'
        push    cx
        call    putc
        pop     cx
        loop    .p
        pop     dx
        pop     cx
        pop     bx
        ret

mode    dw 0
frames  dw 100
bios    db 0
stair   db 0
modex   db 0
vesa    db 0                            ; 1 = H, 2 = V
retimed db 0
c11     db 0
tim_old dw 0, 0, 0, 0
tim_new dw 0, 0, 0, 0
srow    dw 0
; standard modes drawn through the BIOS: mode, width, height, colour
stdtab  dw 0Dh, 320, 200, 15,  0Eh, 640, 200, 15,  10h, 640, 350, 15,  12h, 640, 480, 15
        dw 04h, 320, 200, 3,   05h, 320, 200, 3,   06h, 640, 200, 1,   11h, 640, 480, 1,  0
vbe     dw 0
before  db 0
during  db 0
resync  db 0
after   db 0
c0a     dw 0
c0b     dw 0
draw    db 0
pixval  db 0
xres    dw 0
yres    dw 0
bpline  dw 0
bypp    dw 0
gmult   dw 1
bank    dw 0

m_usage  db 'DOTMODE <hexmode> [frames [letters]]: set the mode, draw a frame, read the dot-clock status, back to text', 13, 10
         db '  S staircase, X Mode X (with mode 13), V VESA timing (with mode 105), H only its line length', 13, 10, '$'
m_rt1    db 13, 10, '  CRTC: line $'
m_to     db ' -> $'
m_rt2    db ' dots, sync at $'
m_rt3    db '; frame $'
m_rt4    db ' lines, sync at $'
m_mode   db 'mode $'
m_vbe    db ': 4F02 -> $'
m_geo    db ', $'
m_bpl    db ' bpl $'
m_before db 13, 10, '  before: $'
m_during db 13, 10, '  in the mode: $'
m_resync db ', resyncs $'
m_c0a    db ', C0 at 00h $'
m_c0b    db ' at 11h $'
m_after  db 13, 10, '  back in text: $'
m_fam    db ' family $'
m_lock   db ' locked$'
m_slv    db ' slaved$'
m_busy   db ' BUSY$'
m_out    db ' output-stage$'
m_crlf   db 13, 10, '$'

modeinfo: times 256 db 0
