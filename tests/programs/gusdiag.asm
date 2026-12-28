; GUSDIAG.COM - read this fork's Gravis UltraSound diagnostics (z486nv test builds from 2026-12-28 on,
; ports 2DEh/2DFh): how often and how long the card's chip clock waited for its sample memory in the DDR3,
; and whether it fell behind for good.
;   GUSDIAG      hold the counters still, print them, let them run on
;   GUSDIAG C    clear the counters (then run the program to be measured, then GUSDIAG)
; What the numbers mean: the card's GF1 chip runs on a clock the core makes; while a sample is fetched that
; clock stands still, and the transitions it misses are owed and delivered afterwards at up to 2.28 times the
; chip's rate. "most owed" is the largest debt seen (255 = the limit); "transitions lost" counts those that
; fell due while the debt was at its limit: from then on the chip runs that far behind. "reads from the
; cache" / "from the DDR3" are the sample reads answered by the fork's sample cache (or, with the cache off,
; by the last word read) and those that waited for the DDR3. "longest wait" is in cycles of the 45 MHz SoC
; clock. Byte map at 2DFh (index at 2DEh): 0-2 lost, 3 most owed, 4-5 longest wait, 6 flags, 7 5Ah,
; 8-10 reads from the cache, 11-13 from the DDR3. A write to 2DFh: bit 0 clears, bit 1 holds the counters.
; nasm -f bin gusdiag.asm -o GUSDIAG.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        cpu     386
        org     100h

IDX     equ 2DEh
DAT     equ 2DFh

start:  mov     si, 81h
.skip:  lodsb
        cmp     al, ' '
        je      .skip
        and     al, 0DFh
        cmp     al, 'C'
        jne     .snap
        mov     dx, DAT
        mov     al, 1                   ; clear
        out     dx, al
        mov     dx, m_cleared
        call    puts
        jmp     exit

.snap:  mov     dx, DAT
        mov     al, 2                   ; hold the counters still
        out     dx, al
        mov     di, buf                 ; the 16 bytes
        xor     bl, bl
.rd:    mov     dx, IDX
        mov     al, bl
        out     dx, al
        mov     dx, DAT
        in      al, dx
        mov     [di], al
        inc     di
        inc     bl
        cmp     bl, 16
        jb      .rd
        mov     dx, DAT
        xor     al, al                  ; let them run on
        out     dx, al
        cmp     byte [buf+7], 5Ah
        je      .ok
        mov     dx, m_none
        call    puts
        jmp     exit

.ok:    mov     dx, m_banner
        call    puts
        mov     dx, m_on
        test    byte [buf+6], 1
        jnz     .c1
        mov     dx, m_off
.c1:    call    puts
        mov     dx, m_cache
        call    puts
        mov     dx, m_on
        test    byte [buf+6], 2
        jnz     .c2
        mov     dx, m_off
.c2:    call    puts

        mov     dx, m_lost
        call    puts
        mov     eax, [buf]
        and     eax, 00FFFFFFh
        call    putdec
        mov     dx, m_owed
        call    puts
        movzx   eax, byte [buf+3]
        call    putdec
        mov     dx, m_long
        call    puts
        movzx   eax, word [buf+4]
        call    putdec
        mov     dx, m_hits
        call    puts
        mov     eax, [buf+8]
        and     eax, 00FFFFFFh
        call    putdec
        mov     dx, m_miss
        call    puts
        mov     eax, [buf+11]
        and     eax, 00FFFFFFh
        call    putdec
        mov     dx, m_crlf
        call    puts

exit:   mov     ax, 4C00h
        int     21h

; print EAX in decimal
putdec: push    ebx
        push    edx
        push    di
        mov     di, numend
        mov     ebx, 10
.d:     xor     edx, edx
        div     ebx
        add     dl, '0'
        dec     di
        mov     [di], dl
        test    eax, eax
        jnz     .d
        mov     dx, di
        call    puts
        pop     di
        pop     edx
        pop     ebx
        ret

puts:   mov     ah, 9
        int     21h
        ret

m_banner  db 'GUSDIAG: card $'
m_cache   db ', sample cache $'
m_on      db 'on$'
m_off     db 'off$'
m_lost    db 13, 10, 'transitions lost:  $'
m_owed    db '   most owed: $'
m_long    db '   longest wait (cycles): $'
m_hits    db 13, 10, 'reads from the cache: $'
m_miss    db '   from the DDR3: $'
m_crlf    db 13, 10, '$'
m_cleared db 'GUSDIAG: counters cleared', 13, 10, '$'
m_none    db 'GUSDIAG: no diagnostics at 2DEh/2DFh (not a z486nv test build with them)', 13, 10, '$'
numbuf    times 12 db 0
numend    db '$'
buf       times 16 db 0
