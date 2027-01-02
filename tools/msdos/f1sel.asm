; f1sel.asm -- F1SEL.COM, the last line of the disk's AUTOEXEC.BAT
; (tools/msdos/build.mk): types the program for this machine into the BIOS's
; keyboard buffer and ends, so COMMAND.COM runs it as if typed, with nothing
; of this left in memory and nothing of the batch file left to run after it.
; (FujiNet Golf's GSEL.COM.) One program so far, for a VGA or an MCGA; on
; another machine it says so itself.
.8086
                NAME    f1sel

_TEXT           SEGMENT BYTE PUBLIC 'CODE'
                ASSUME  CS:_TEXT, DS:_TEXT, ES:NOTHING
                ORG     100h
start:          cld
                mov     si, offset vganame
                mov     ax, 40h
                mov     es, ax
                mov     di, 1Eh                 ; the buffer, 001E..003D
                cli
                mov     es:[1Ah], di            ; its head
key:            lodsb
                or      al, al
                jz      done
                xor     ah, ah
                cmp     al, 0Dh
                jne     put
                mov     ah, 1Ch                 ; ENTER's scan code
put:            stosw
                jmp     key
done:           mov     es:[1Ch], di            ; its tail
                sti
                mov     ax, 4C00h
                int     21h
vganame         DB      'F1VGA', 0Dh, 0
_TEXT           ENDS
                END     start
