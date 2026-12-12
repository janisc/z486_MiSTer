; VRAMTEST.COM - banked VRAM write/read-back test for VBE mode 101h (640x480x256).
;
;   VRAMTEST [mode_hex]          default 101
;
; Pass 1: bank select through INT 10h 4F05 (VBE window A), fill banks 0-4 with a
;         bank-specific pattern, then read every bank back and count mismatches.
; Pass 2: same, but bank select by direct OUT 3CDh (ET4000 segment select, rd=wr=bank).
; Pass 3: split read/write banks: write bank 1 via 3CD=01h with read bank 0, then read
;         through 3CD=10h (rd=1) - checks that the two nibbles are honoured separately.
; Results are printed in text mode afterwards.
;
; nasm -f bin vramtest.asm -o VRAMTEST.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        org 100h
        cpu 386

NBANKS  equ 5

start:
        cld
        mov     si, 81h
        call    skip_spaces
        cmp     al, 0Dh
        je      .nomode
        call    parse_hex
        mov     [mode], bx
.nomode:
        mov     ax, 4F02h
        mov     bx, [mode]
        int     10h
        mov     [r4f02], ax
        cmp     ax, 004Fh
        jne     .done

        ; ---- pass 1: VBE 4F05 banking
        mov     byte [use_port], 0
        mov     byte [pat_base], 11h
        call    fill_all
        call    verify_all
        mov     si, res1
        call    copy_results

        ; ---- pass 2: direct 3CD banking
        mov     byte [use_port], 1
        mov     byte [pat_base], 55h
        call    fill_all
        call    verify_all
        mov     si, res2
        call    copy_results

        ; ---- pass 3: split nibbles. write bank 1 with rd bank 0 selected
        mov     dx, 3CDh
        mov     al, 01h                 ; rd=0 wr=1
        out     dx, al
        mov     ax, 0A000h
        mov     es, ax
        xor     di, di
        mov     ax, 0C3C3h
        mov     cx, 8000h
        rep     stosw
        mov     al, 00h                 ; rd=0 wr=0 : reading bank 0 must NOT show C3
        out     dx, al
        mov     al, [es:1234h]
        mov     [split_b0], al
        mov     al, 10h                 ; rd=1 wr=0 : reading bank 1 must show C3
        out     dx, al
        mov     al, [es:1234h]
        mov     [split_b1], al
        xor     al, al
        out     dx, al

.done:
        mov     ax, 0003h
        int     10h

        mov     dx, m_title
        call    print
        mov     ax, [r4f02]
        call    put_hex16
        mov     dx, m_crlf
        call    print
        cmp     word [r4f02], 004Fh
        jne     .exit

        mov     dx, m_p1
        call    print
        mov     si, res1
        call    print_results
        mov     dx, m_p2
        call    print
        mov     si, res2
        call    print_results
        mov     dx, m_p3
        call    print
        mov     al, [split_b0]
        call    put_hex8
        mov     dx, m_p3b
        call    print
        mov     al, [split_b1]
        call    put_hex8
        mov     dx, m_crlf
        call    print
.exit:
        mov     ax, 4C00h
        int     21h

; ---------------------------------------------------------------- bank select
; bl = bank
set_bank:
        push    ax
        push    bx
        push    dx
        cmp     byte [use_port], 0
        jne     .port
        mov     ax, 4F05h
        movzx   dx, bl
        xor     bx, bx
        int     10h
        jmp     .out
.port:
        mov     al, bl
        shl     al, 4
        or      al, bl
        mov     dx, 3CDh
        out     dx, al
.out:
        pop     dx
        pop     bx
        pop     ax
        ret

; pattern byte for bank bl, offset di: (pat_base + bank*37 + (di>>8) + di) & FF
pattern:                                ; -> al
        mov     al, bl
        mov     ah, 37
        mul     ah
        add     al, [pat_base]
        mov     ah, al
        mov     al, [di_hi]
        add     al, ah
        ret

fill_all:
        mov     ax, 0A000h
        mov     es, ax
        xor     bl, bl
.bank:
        call    set_bank
        xor     di, di
.row:                                   ; 256-byte rows: base + row index, then + column
        mov     ax, di
        shr     ax, 8
        mov     [di_hi], al
        call    pattern
        mov     ah, al
        mov     cx, 256
.col:
        mov     al, ah
        add     al, cl                  ; column term (cl counts down; fine, it is only a pattern)
        stosb
        dec     cx
        jnz     .col
        test    di, di
        jnz     .row
        inc     bl
        cmp     bl, NBANKS
        jb      .bank
        ret

; results table: per bank  dw mismatches, dw first_off, db exp, db got   (6 bytes)
verify_all:
        mov     ax, 0A000h
        mov     es, ax
        mov     si, res_tmp
        xor     bl, bl
.bank:
        call    set_bank
        xor     di, di
        xor     bp, bp                  ; mismatch count
        mov     word [si+2], 0FFFFh
.row:
        mov     ax, di
        shr     ax, 8
        mov     [di_hi], al
        call    pattern
        mov     ah, al
        mov     cx, 256
.col:
        mov     al, ah
        add     al, cl
        cmp     al, [es:di]
        je      .ok
        inc     bp
        cmp     word [si+2], 0FFFFh
        jne     .ok
        mov     [si+2], di
        mov     [si+4], al
        mov     dl, [es:di]
        mov     [si+5], dl
.ok:
        inc     di
        dec     cx
        jnz     .col
        test    di, di
        jnz     .row
        mov     [si], bp
        add     si, 6
        inc     bl
        cmp     bl, NBANKS
        jb      .bank
        ret

copy_results:                           ; res_tmp -> [si]
        push    si
        pop     di
        mov     si, res_tmp
        push    ds
        pop     es
        mov     cx, 6*NBANKS
        rep     movsb
        ret

print_results:                          ; si -> table
        xor     bl, bl
.b:
        push    si
        mov     dx, m_bank
        call    print
        mov     al, bl
        call    put_hex8
        mov     dx, m_colon
        call    print
        mov     ax, [si]
        test    ax, ax
        jnz     .bad
        mov     dx, m_ok
        call    print
        jmp     .next
.bad:
        call    put_hex16
        mov     dx, m_mism
        call    print
        mov     ax, [si+2]
        call    put_hex16
        mov     dx, m_exp
        call    print
        mov     al, [si+4]
        call    put_hex8
        mov     dx, m_got
        call    print
        mov     al, [si+5]
        call    put_hex8
        mov     dx, m_crlf
        call    print
.next:
        pop     si
        add     si, 6
        inc     bl
        cmp     bl, NBANKS
        jb      .b
        ret

; ---------------------------------------------------------------- helpers
print:  push    ax
        mov     ah, 9
        int     21h
        pop     ax
        ret

put_hex16:
        push    ax
        mov     al, ah
        call    put_hex8
        pop     ax
put_hex8:
        push    ax
        shr     al, 4
        call    put_nib
        pop     ax
put_nib:
        push    dx
        and     al, 0Fh
        add     al, '0'
        cmp     al, '9'
        jbe     .p
        add     al, 7
.p:     mov     dl, al
        mov     ah, 2
        int     21h
        pop     dx
        ret

skip_spaces:
        lodsb
        cmp     al, ' '
        je      skip_spaces
        dec     si
        ret

parse_hex:                              ; si -> text, returns bx
        xor     bx, bx
.l:     lodsb
        cmp     al, '0'
        jb      .e
        cmp     al, '9'
        jbe     .d
        or      al, 20h
        cmp     al, 'a'
        jb      .e
        cmp     al, 'f'
        ja      .e
        sub     al, 'a'-10
        jmp     .s
.d:     sub     al, '0'
.s:     shl     bx, 4
        or      bl, al
        jmp     .l
.e:     dec     si
        ret

; ---------------------------------------------------------------- data
mode        dw 101h
r4f02       dw 0
use_port    db 0
pat_base    db 0
di_hi       db 0
split_b0    db 0
split_b1    db 0
m_title     db 'VRAMTEST 640x480x256 banked memory test, 4F02 -> $'
m_crlf      db 0Dh, 0Ah, '$'
m_p1        db 'pass 1 (INT10 4F05 banking):', 0Dh, 0Ah, '$'
m_p2        db 'pass 2 (OUT 3CD banking):', 0Dh, 0Ah, '$'
m_p3        db 'pass 3 split rd/wr: bank0 byte (expect not C3) = $'
m_p3b       db '  bank1 byte (expect C3) = $'
m_bank      db '  bank $'
m_colon     db ': $'
m_ok        db 'ok', 0Dh, 0Ah, '$'
m_mism      db 'h mismatches, first at $'
m_exp       db 'h exp $'
m_got       db ' got $'
res1        times 6*NBANKS db 0
res2        times 6*NBANKS db 0
res_tmp     times 6*NBANKS db 0
