; FPUTEST.COM - run x87 instructions one by one; EMM386's halt screen prints CS:IP,
; which the listing (fputest.lst) maps to the instruction. Also prints progress.
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        org 100h
start:  mov     dx, m_start
        call    print
        fninit                      ; 1
        mov     dx, m_fninit
        call    print
        fnstsw  [sw]                ; 2
        mov     dx, m_fnstsw
        call    print
        fnstcw  [cw]                ; 3
        mov     dx, m_fnstcw
        call    print
        fwait                       ; 4
        mov     dx, m_fwait
        call    print
        fld1                        ; 5
        fldz                        ; 6
        faddp   st1, st0            ; 7
        fstp    qword [tmp]         ; 8
        mov     dx, m_arith
        call    print
        fnstenv [env]               ; 9
        mov     dx, m_fnstenv
        call    print
        fldcw   [cw]                ; 10
        fnsave  [save]              ; 11
        frstor  [save]              ; 12
        mov     dx, m_save
        call    print
        mov     ax, [cw]
        call    hex16
        mov     dx, m_cwtxt
        call    print
        mov     ax, [sw]
        call    hex16
        mov     dx, m_swtxt
        call    print
        int     20h

print:  mov     ah, 9
        int     21h
        ret
hex16:  push    ax
        mov     al, ah
        call    hex8
        pop     ax
hex8:   push    ax
        shr     al, 4
        call    nib
        pop     ax
nib:    and     al, 0Fh
        add     al, '0'
        cmp     al, '9'
        jbe     .p
        add     al, 7
.p:     mov     dl, al
        mov     ah, 2
        int     21h
        ret

m_start   db 'FPUTEST: start', 13, 10, '$'
m_fninit  db 'fninit ok', 13, 10, '$'
m_fnstsw  db 'fnstsw ok', 13, 10, '$'
m_fnstcw  db 'fnstcw ok', 13, 10, '$'
m_fwait   db 'fwait ok', 13, 10, '$'
m_arith   db 'fld1/fldz/faddp/fstp ok', 13, 10, '$'
m_fnstenv db 'fnstenv ok', 13, 10, '$'
m_save    db 'fldcw/fnsave/frstor ok', 13, 10, '$'
m_cwtxt   db ' = control word', 13, 10, '$'
m_swtxt   db ' = status word after fninit', 13, 10, '$'
sw      dw 0
cw      dw 0
tmp     dq 0
env     times 28 db 0
save    times 108 db 0
