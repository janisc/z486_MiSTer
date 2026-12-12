; VGATIME.COM - frame on the screen edges plus the horizontal timing the VGA is programmed with.
;
; Keys: 1 = text 80x25 (720 dots), 2 = mode 13h (320x200, 640 dots), 3 = mode 12h (640x480),
;       4 = mode 0Dh (320x200x16, halved dot clock), Esc = quit.
;
; Every mode draws a white frame on its outermost pixels, a red one 8 pixels in and a yellow
; centre line. If a band of the screen is empty, the frame shows whether the picture was cut off
; (a white edge is missing) or squeezed (all edges visible, frame narrower than the screen).
; On a standard VGA the active part of every line lasts about 25.4 us in all four modes, so a
; display that fills the screen in text mode should fill it the same way in the others.
;
; nasm -f bin -o VGATIME.COM vgatime.asm
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

cpu 386
org 100h

start:
        mov     al,'1'
dispatch:
        cmp     al,27
        je      quit
        mov     si,modes
.find:  cmp     byte [si],0
        je      .wait
        cmp     al,[si]
        je      .found
        add     si,6
        jmp     .find
.wait:  xor     ah,ah
        int     16h
        jmp     dispatch
.found: mov     al,[si+1]
        mov     [cur_mode],al
        mov     ax,[si+2]
        mov     [scr_w],ax
        mov     ax,[si+4]
        mov     [scr_h],ax
        xor     ah,ah
        mov     al,[cur_mode]
        int     10h
        call    draw_frames
        call    show_info
        xor     ah,ah
        int     16h
        jmp     dispatch
quit:   mov     ax,0003h
        int     10h
        mov     ax,4C00h
        int     21h

; key, BIOS mode, width, height
modes:  db      '1',03h
        dw      80,25
        db      '2',13h
        dw      320,200
        db      '3',12h
        dw      640,480
        db      '4',0Dh
        dw      320,200
        db      0

; ---------------------------------------------------------------- frames

draw_frames:
        cmp     byte [cur_mode],03h
        je      .text
        mov     word [rx0],0
        mov     word [ry0],0
        mov     ax,[scr_w]
        dec     ax
        mov     [rx1],ax
        mov     ax,[scr_h]
        dec     ax
        mov     [ry1],ax
        mov     byte [rcol],15
        call    rect
        add     word [rx0],8
        add     word [ry0],8
        sub     word [rx1],8
        sub     word [ry1],8
        mov     byte [rcol],12
        call    rect
        mov     ax,[scr_w]
        shr     ax,1
        mov     [rx0],ax
        mov     [rx1],ax
        mov     byte [rcol],14
        call    rect
        ret
.text:  push    es
        mov     ax,0B800h
        mov     es,ax
        mov     ax,0FDBh                ; white full block
        xor     di,di
        mov     cx,80
        rep     stosw
        mov     di,24*160
        mov     cx,80
        rep     stosw
        mov     di,160
        mov     cx,23
.tl:    mov     [es:di],ax
        mov     [es:di+158],ax
        add     di,160
        loop    .tl
        pop     es
        ret

; outline of (rx0,ry0)-(rx1,ry1) in colour rcol, through the BIOS
rect:   mov     cx,[rx0]
.h:     mov     dx,[ry0]
        call    pix
        mov     dx,[ry1]
        call    pix
        inc     cx
        cmp     cx,[rx1]
        jbe     .h
        mov     dx,[ry0]
.v:     mov     cx,[rx0]
        call    pix
        mov     cx,[rx1]
        call    pix
        inc     dx
        cmp     dx,[ry1]
        jbe     .v
        ret

pix:    push    cx
        push    dx
        mov     ah,0Ch
        mov     al,[rcol]
        xor     bh,bh
        int     10h
        pop     dx
        pop     cx
        ret

; ---------------------------------------------------------------- timing

show_info:
        mov     ah,02h
        xor     bh,bh
        mov     dx,0202h
        int     10h

        mov     dx,3CCh                 ; misc output (read address)
        in      al,dx
        mov     [r_misc],al
        mov     dx,3C4h                 ; sequencer clocking mode
        mov     al,1
        out     dx,al
        inc     dx
        in      al,dx
        mov     [r_seq1],al
        xor     bx,bx
.cr:    mov     dx,3D4h
        mov     al,bl
        out     dx,al
        inc     dx
        in      al,dx
        mov     [crtc+bx],al
        inc     bx
        cmp     bx,19h
        jb      .cr

        mov     byte [cw],9             ; SEQ1 bit 0: 8-dot characters
        test    byte [r_seq1],1
        jz      .w9
        mov     byte [cw],8
.w9:    mov     dword [clk],0
        mov     al,[r_misc]
        shr     al,2
        and     al,3
        cmp     al,0
        jne     .c1
        mov     dword [clk],25175
.c1:    cmp     al,1
        jne     .c2
        mov     dword [clk],28322
.c2:    test    byte [r_seq1],8         ; SEQ1 bit 3: dot clock / 2
        jz      .c3
        shr     dword [clk],1
.c3:
        movzx   ebx,byte [cw]
        movzx   eax,byte [crtc+1]       ; horizontal display end
        inc     eax
        mul     ebx
        mov     [act],eax
        movzx   eax,byte [crtc+0]       ; horizontal total
        add     eax,5
        mul     ebx
        mov     [tot],eax
        ; retrace ends at the first character count after the start whose low 5 bits
        ; match CR05[4:0]; the counter wraps at the total, which modes such as 0Dh use
        mov     dl,[crtc+0]
        add     dl,5                    ; total in characters
        mov     ah,[crtc+5]
        and     ah,1Fh
        mov     al,[crtc+4]             ; counter
        xor     ecx,ecx                 ; characters of retrace
.e:     inc     ecx
        inc     al
        cmp     al,dl
        jb      .ew
        xor     al,al
.ew:    mov     dh,al
        and     dh,1Fh
        cmp     dh,ah
        je      .ed
        cmp     ecx,64                  ; a short total may never reach the value
        jb      .e
.ed:
        movzx   eax,byte [crtc+4]
        add     ecx,eax
        mul     ebx
        mov     [hrs],eax
        mov     eax,ecx
        mul     ebx
        mov     [hre],eax

        mov     bl,[crtc+7]             ; overflow
        movzx   eax,byte [crtc+12h]
        test    bl,02h
        jz      .v1
        add     eax,256
.v1:    test    bl,40h
        jz      .v2
        add     eax,512
.v2:    inc     eax
        mov     [vde],eax
        movzx   eax,byte [crtc+6]
        test    bl,01h
        jz      .v3
        add     eax,256
.v3:    test    bl,20h
        jz      .v4
        add     eax,512
.v4:    add     eax,2
        mov     [vtot],eax

        ; "Mode 13h, 8-dot, 25.175 MHz"
        mov     si,s_mode
        call    print_str
        mov     al,[cur_mode]
        call    hex8
        mov     si,s_h
        call    print_str
        movzx   eax,byte [cw]
        xor     cx,cx
        call    print_num
        mov     si,s_dot
        call    print_str
        mov     eax,[clk]
        test    eax,eax
        jz      .unk
        mov     ebx,1000
        mov     cx,3
        call    print_fix
        mov     si,s_mhz
        call    print_str
        jmp     .l2
.unk:   mov     si,s_unk
        call    print_str
.l2:    ; "Active 640 of 800 dots"
        mov     si,s_act
        call    print_str
        mov     eax,[act]
        xor     cx,cx
        call    print_num
        mov     si,s_of
        call    print_str
        mov     eax,[tot]
        call    print_num
        mov     si,s_dots
        call    print_str
        ; "Sync 672-768, 31.46 kHz"
        mov     si,s_sync
        call    print_str
        mov     eax,[hrs]
        xor     cx,cx
        call    print_num
        mov     al,'-'
        call    putc
        mov     eax,[hre]
        call    print_num
        cmp     dword [clk],0
        je      .l3
        mov     si,s_comma
        call    print_str
        mov     eax,[clk]               ; line rate in 1/100 kHz = clk * 100 / total
        mov     ebx,100
        mul     ebx
        div     dword [tot]
        mov     ebx,100
        mov     cx,2
        call    print_fix
        mov     si,s_khz
        call    print_str
        ; "Active time 25.4 us"
        mov     si,s_time
        call    print_str
        mov     eax,[act]               ; 1/10 us = dots * 10000 / clk
        mov     ebx,10000
        mul     ebx
        div     dword [clk]
        mov     ebx,10
        mov     cx,1
        call    print_fix
        mov     si,s_us
        call    print_str
        jmp     .l4
.l3:    call    newline
.l4:    ; "Lines 400 of 449"
        mov     si,s_lines
        call    print_str
        mov     eax,[vde]
        xor     cx,cx
        call    print_num
        mov     si,s_of
        call    print_str
        mov     eax,[vtot]
        call    print_num
        call    newline
        ; raw registers
        mov     si,s_raw
        call    print_str
        xor     bx,bx
.rw:    mov     al,' '
        call    putc
        mov     al,[crtc+bx]
        call    hex8
        inc     bx
        cmp     bx,6
        jb      .rw
        mov     si,s_misc
        call    print_str
        mov     al,[r_misc]
        call    hex8
        mov     si,s_seq
        call    print_str
        mov     al,[r_seq1]
        call    hex8
        mov     si,s_tail
        call    print_str
        ret

; ---------------------------------------------------------------- output

putc:   push    ax
        push    bx
        mov     ah,0Eh
        mov     bx,000Fh
        int     10h
        pop     bx
        pop     ax
        ret

; next row, column 2 (keeps the text off the frame)
newline:
        push    ax
        push    bx
        push    cx
        push    dx
        mov     ah,03h
        xor     bh,bh
        int     10h
        inc     dh
        mov     dl,2
        mov     ah,02h
        int     10h
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret

print_str:
        lodsb
        test    al,al
        jz      .done
        cmp     al,10
        jne     .ch
        call    newline
        jmp     print_str
.ch:    call    putc
        jmp     print_str
.done:  ret

; eax unsigned, cx minimum digits (zero padded)
print_num:
        push    ebx
        push    edx
        push    si
        mov     ebx,10
        xor     si,si
.d:     xor     edx,edx
        div     ebx
        push    dx
        inc     si
        test    eax,eax
        jnz     .d
.pad:   cmp     si,cx
        jae     .out
        push    word 0
        inc     si
        jmp     .pad
.out:   pop     ax
        add     al,'0'
        call    putc
        dec     si
        jnz     .out
        pop     si
        pop     edx
        pop     ebx
        ret

; eax / ebx printed with cx decimals (ebx = 10^cx)
print_fix:
        xor     edx,edx
        div     ebx
        push    edx
        push    cx
        xor     cx,cx
        call    print_num
        mov     al,'.'
        call    putc
        pop     cx
        pop     eax
        call    print_num
        ret

hex8:   push    ax
        shr     al,4
        call    .nib
        pop     ax
        and     al,0Fh
.nib:   cmp     al,10
        jb      .dig
        add     al,'A'-10-'0'
.dig:   add     al,'0'
        call    putc
        ret

; ---------------------------------------------------------------- data

s_mode  db      "Mode ",0
s_h     db      "h, ",0
s_dot   db      "-dot, ",0
s_mhz   db      " MHz",10,0
s_unk   db      "clock unknown",10,0
s_act   db      "Active ",0
s_of    db      " of ",0
s_dots  db      " dots",10,0
s_sync  db      "Sync ",0
s_comma db      ", ",0
s_khz   db      " kHz",10,0
s_time  db      "Active time ",0
s_us    db      " us",10,0
s_lines db      "Lines ",0
s_raw   db      "CR0-5",0
s_misc  db      10,"MISC ",0
s_seq   db      " SEQ1 ",0
s_tail  db      10,10,"Std VGA: 25.4 us in every mode",10
        db      "1 text 2 13h 3 12h 4 0Dh Esc",0

cur_mode db     0
rcol    db      0
r_misc  db      0
r_seq1  db      0
cw      db      0
scr_w   dw      0
scr_h   dw      0
rx0     dw      0
ry0     dw      0
rx1     dw      0
ry1     dw      0
clk     dd      0
act     dd      0
tot     dd      0
hrs     dd      0
hre     dd      0
vde     dd      0
vtot    dd      0
crtc    times 19h db 0
