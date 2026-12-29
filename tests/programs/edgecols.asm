; EDGECOLS.COM [mode] [Z] - is the last column of a VESA picture on the screen? (any bits per pixel)
;   nasm -f bin -o EDGECOLS.COM edgecols.asm
;
; Sets the VESA mode (hex, default 10E = 320x200 in 16 bits), clears the picture to black and draws white
; one-pixel lines: columns 0, 2, 4, 6 and the last four even-spaced ones (W-7, W-5, W-3, W-1), the top row and
; the bottom row. A key returns to text mode 3.
;
; A VGA card shows four lines at the right edge, as at the left. With the last picture column missing there
; are three at the right and the top and bottom lines end one pixel early. Made for the 320-wide modes, whose
; dots last two pixel clocks in the native output's line fetcher (svga_linebuf.sv, dotdiv); FIRSTDOT.COM does
; the same for 800x600.
;
;   Z after the mode: also set CRTC 16h (end vertical blanking) to 0 once the picture is drawn. In a mode with
;   fewer than 512 lines a frame then ends inside the blanking and the blanking must end exactly at line 0, so
;   the top row stays as high as the bottom one (a card that blanks line 0 halves it in a double-scanned mode).
;
; Uses the mode's own numbers from VBE function 4F01h (width, height, bytes per line, bits per pixel, window
; granularity) and moves window A with 4F05h, so any packed-pixel mode with a window at A000h works.
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        cpu 386
        org 100h

start:  cld
        mov si, 81h
        xor bx, bx
        xor cx, cx                      ; digits seen
.next:  lodsb
        cmp al, 0Dh
        je .done
        cmp al, ' '
        je .next
        or al, 20h
        cmp al, '0'
        jb .done
        cmp al, '9'
        jbe .dig
        cmp al, 'a'
        jb .done
        cmp al, 'f'
        ja .done
        sub al, 'a' - 10
        jmp .add
.dig:   sub al, '0'
.add:   shl bx, 4
        or bl, al
        inc cx
        jmp .next
.done:  cmp al, 'z'                     ; the loop skips spaces and stops at the first non-hex letter
        jne .nz
        mov byte [zflag], 1
.nz:    or cx, cx
        jnz .have
        mov bx, 10Eh
.have:  mov [mode], bx

        mov ax, 4F01h                   ; mode information
        mov cx, [mode]
        mov di, info
        push ds
        pop es
        int 10h
        cmp ax, 004Fh
        jne novbe
        mov ax, [info + 12h]            ; XResolution
        mov [wid], ax
        mov ax, [info + 14h]            ; YResolution
        mov [hgt], ax
        mov ax, [info + 10h]            ; BytesPerScanLine
        mov [lbytes], ax
        mov al, [info + 19h]            ; BitsPerPixel
        add al, 7
        shr al, 3
        mov [bypp], al
        mov ax, [info + 4]              ; WinGranularity in KB
        or ax, ax
        jnz .g
        mov ax, 64
.g:     mov [gran], ax

        mov ax, 4F02h
        mov bx, [mode]
        int 10h
        cmp ax, 004Fh
        jne novbe
        mov ax, 0A000h
        mov es, ax

        ; clear: bytes per line * height, 64 KB at a time
        movzx eax, word [lbytes]
        movzx ecx, word [hgt]
        mul ecx
        mov [total], eax
        xor ebp, ebp                    ; offset of the current 64 KB block
.clr:   mov eax, ebp
        call setwin
        xor di, di
        mov cx, 8000h
        xor ax, ax
        rep stosw
        add ebp, 10000h
        cmp ebp, [total]
        jb .clr
        mov dword [curwin], -1

        ; vertical lines
        mov si, cols
        mov ax, [wid]
        sub ax, 7
        mov [cols + 8], ax
        add ax, 2
        mov [cols + 10], ax
        add ax, 2
        mov [cols + 12], ax
        add ax, 2
        mov [cols + 14], ax
        mov cx, 8
.col:   push cx
        lodsw
        mov [x], ax
        mov word [y], 0
.row:   call pixel
        inc word [y]
        mov ax, [y]
        cmp ax, [hgt]
        jb .row
        pop cx
        loop .col
        ; top and bottom rows
        mov word [y], 0
        call hline
        mov ax, [hgt]
        dec ax
        mov [y], ax
        call hline

        cmp byte [zflag], 0
        je .key
        mov dx, 3D4h
        mov ax, 0016h                   ; CRTC 16h = 0
        out dx, ax
.key:   xor ah, ah
        int 16h
        mov ax, 3
        int 10h
        mov ax, 4C00h
        int 21h

novbe:  mov ax, 3
        int 10h
        mov dx, m_novbe
        mov ah, 9
        int 21h
        mov ax, 4C01h
        int 21h

hline:  mov word [x], 0
.h:     call pixel
        inc word [x]
        mov ax, [x]
        cmp ax, [wid]
        jb .h
        ret

; white pixel at (x, y): every byte FFh
pixel:  movzx eax, word [y]
        movzx ecx, word [lbytes]
        mul ecx
        movzx ecx, word [x]
        movzx edx, byte [bypp]
        imul ecx, edx
        add eax, ecx
        movzx cx, byte [bypp]
.b:     push eax
        push cx
        call putff
        pop cx
        pop eax
        inc eax
        loop .b
        ret

; byte FFh at linear offset eax of the picture
putff:  push eax
        call setwin
        pop eax
        mov ebx, eax
        movzx ecx, word [gran]
        shl ecx, 10
        xor edx, edx
        div ecx                         ; edx = offset inside the window position
        mov di, dx
        mov byte [es:di], 0FFh
        ret

; window A so that linear offset eax is inside it (granularity steps)
setwin: movzx ecx, word [gran]
        shl ecx, 10
        xor edx, edx
        div ecx                         ; eax = window position
        cmp eax, [curwin]
        je .same
        mov [curwin], eax
        pushad
        push es
        mov dx, ax
        mov ax, 4F05h
        xor bx, bx
        int 10h
        pop es
        popad
.same:  ret

m_novbe db 'EDGECOLS: VESA mode not available', 13, 10, '$'
mode    dw 0
zflag   db 0
wid     dw 0
hgt     dw 0
lbytes  dw 0
bypp    db 0
gran    dw 64
x       dw 0
y       dw 0
total   dd 0
curwin  dd -1
cols    dw 0, 2, 4, 6, 0, 0, 0, 0
info    times 256 db 0
