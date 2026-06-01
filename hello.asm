// C64 KickAssembler - Hello World
// Wypisuje "HELLO C64!" na ekranie

*= $0801 "Basic Upstart"
BasicUpstart(start)

*= $1000 "Main Program"
start:
        // Czyszczenie ekranu
        lda #$93
        jsr $ffd2

        // Ustawienie koloru tekstu na jasny niebieski
        lda #$0e
        sta $d020       // border color
        lda #$06
        sta $d021       // background color

        // Wypisanie tekstu
        ldx #0
loop:
        lda message,x
        beq done
        jsr $ffd2       // KERNAL CHROUT
        inx
        jmp loop

done:
        // Nieskończona pętla (żeby program nie wyszedł)
        jmp done

message:
        .text "HELLO C64! GREETINGS FROM KICKASSEMBLER!"
        .byte 13, 13
        .text "CODED IN 2026... ON LINUX!"
        .byte 0
