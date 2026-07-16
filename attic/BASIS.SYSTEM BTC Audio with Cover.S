; BASIS.SYSTEM launcher for BTC Audio Playback (with cover art)
; by Frank Milliron
; using ProRWTS2 by Peter Ferrie and BTC.SYSTEM by Oliver Schmidt
; January 28, 2019
;
; To assemble using ACME under macOS: Start "Wine Stable" application
; cd /Users/Frank/Desktop/Vintage\ Computers/Apple\ II/Assemblers/acme0.96.4win
; wine acme.exe -v (drop this file)  v=verbose mode

!cpu 6502 ; should work on ][+

;****************************************************************
;*                           Equates                            *
;****************************************************************

; ProRWTS2 equates
auxreq  = $51 ; set to 1 to read/write aux memory, else main
sizelo  = $52 ; size - number of bytes to load (low byte)
sizehi  = $53 ; size - number of bytes to load (high byte)
reqcmd  = $54 ; requested command - set to 1 for cmdread
ldrlo   = $55 ; load address (low byte)
ldrhi   = $56 ; load address (high byte)
namlo   = $57 ; address with name of file to load (low byte)
namhi   = $58 ; address with name of file to load (high byte)
treeidx = $F6 ; (internal) index into tree block
entries = $F8 ; (internal) total number of entries in directory
rwtsinit    = $1100 ; sets up ProRWTS2 (relocates itself to $1000)
hddopendir  = $1003 ; opens file and sets up cache structures, does first load
hddrdwrpart = $1000 ; loads requested data from open file
buffer      = $6000 ; temp while we load ProRWTS binary into memory

; Player equates
emucnt  = $E0 ; number of positive tests for emulation
emuspd  = $E1 ; number of VBL cycles to wait under emulation
relbase = $0C00 ; relocated player core start address

; PlayBTC equates
btc_lo  = $E2 ; current playing page (low byte)
btc_hi  = $E3 ; current playing page (high byte)

; Apple II/ProDOS system equates
resetlo = $03F2 ; reset vector (low byte)
resethi = $03F3 ; reset vector (high byte)
pwrup   = $03F4 ; reset vector power-up check byte
mli     = $BF00 ; ProDOS Machine Language Interface entry point
kbd     = $C000 ; read keyboard
strobe  = $C010 ; clear keyboard buffer
spkr    = $C030 ; click speaker
bus     = $C045 ; test the floating bus for changes (emulator detect)
gfx     = $C050 ; turn on graphics mode
full    = $C052 ; turn on full screen mode
mixed   = $C053 ; turn on mixed mode
pg1     = $C054 ; show page 1
pg2     = $C055 ; show page 2
lores   = $C056 ; turn on lores graphics mode
hires   = $C057 ; turn on hires graphics mode
clran3  = $C05F ; turn off double resolution graphics (in case they're on)
text    = $FB2F ; set TEXT mode
gr      = $FB40 ; set lores mixed graphics mode
setpwrc = $FB6F ; set valid power-up check byte based on reset vector
home    = $FC58 ; clear text screen 1
gs	= $FE1F ; does RTS on //e, clears carry on //gs


;****************************************************************
;*                  Create BASIS.SYSTEM format                  *
;****************************************************************
; When a file is selected, Bitsy Bye launches /VOL/BASIS.SYSTEM with:
;1) ProDOS prefix set to the directory containing the selected file.
;2) Filename of selected file stored at $2006 (filename buffer inside BASIS.SYSTEM)
;3) $280 is set to the name of the root volume
;4) $380 is set to the name of the launched SYS file (ie, /VOL/BASIS.SYSTEM)

!to "BASIS.SYSTEM#ff0000",plain	; CiderPress friendly name
*=$2000				; AKA ORG

	JMP	setup
	!hex	EE EE		; signifies launchable prodos file
	!byte	$41		; prodos path buffer length (65 bytes)
	!fill	65,0		; prodos full path buffer

setup				; copy filename from $2006 to $300 (should be $2047 here)
	LDY	#$41+1		; filename buffer length
-	LDA	$2006-1,Y	; pull from launcher buffer
	STA	$0300-1,Y	; namlo/namhi points here
	DEY
	BNE	-

;****************************************************************
;*                        Load ProRWTS2                         *
;****************************************************************
; loader code cribbed from Peter Ferrie	
	JSR	mli
	!byte	$C4		; get file attributes
	!word	c4_parms
	LDA	c4_parms+5
	STA	ca_parms+2
	LDA	c4_parms+6
	STA	ca_parms+3
	JSR	mli
	!byte	$C8		; open file
	!word	c8_parms	; ->bd5d
	LDA	c8_parms+5
	STA	ca_parms+1
	JSR	mli
	!byte	$CA		; read file
	!word	ca_parms
	JSR	mli
	!byte	$CC		; close
	!word	cc_parms

	JMP	reloc

c4_parms			; bd4b - C4 file attributes
	!byte	$0a
	!word	filename
	!byte	0
	!byte	0
	!word	0
	!byte	0
	!word	0
	!word	0
	!word	0
	!word	0
	!word	0

c8_parms			; bd5d - C8 open file
	!byte	3
	!word	filename
	!word	buffer		; somewhere
	!byte	0

ca_parms			; bd68 - CA read file
	!byte	4
	!byte	$ff

cc_parms			; bd70 - CC close file
	!byte	1
	!byte	0

filename
	!byte	(filename_e-filename)-1
	!text	"PRORWTS2"
filename_e


;****************************************************************
;*                          Relocator                           *
;****************************************************************
reloc	LDY	#0		; relocate player code to relbase
-	LDA	do_rel,Y	; $400/1024 bytes total
	STA	relbase,Y
	LDA	do_rel+$100,Y
	STA	relbase+$100,Y
	LDA	do_rel+$200,Y
	STA	relbase+$200,Y
	LDA	do_rel+$300,Y
	STA	relbase+$300,Y
	DEY
	BNE	-
	JMP	relbase		; execute relocated code


;****************************************************************
;*                      Initialize Player                       *
;****************************************************************
do_rel	!pseudopc relbase {	; relocated player core starts here

init	JSR	emutest		; run emulator test for Virtual ][ / Sweet16
	JSR	testgs		; if we're on a GS, fix a couple things
	STA	strobe		; clear keyboard strobe
	STA	clran3		; turn off double-lores/hires mode in case it's on
	JSR	gr		; set lores mixed graphics mode

	LDY	$300		; filename buffer length
-	LDA	$0301-1,Y	; pull selected file from filename buffer
	EOR	#$80		; strip high bit
	STA	$06D3-1,Y	; show filename of chosen file
	DEY
	BNE	-

	LDY	#$28+1		; print instructions (40/$28 chars)
-	LDA	info-1,Y
	EOR	#$80		; add high bit
	STA	$7D0-1,Y	; last line of screen
	DEY
	BNE	-

	JSR	rwtsinit	; initialize ProRWTS2 (relocates itself to $1000)

	LDA	#$00		; set low bytes to $00
	STA	auxreq		; set load to main memory
	STA	sizelo
	STA	ldrlo
	STA	namlo
	LDA	#$20
	STA	ldrhi		; $2000
	STA	sizehi		; $2000 - first $2000 bytes of BTc file are cover art
	LDA	#$03
	STA	namhi		; $0300
	LDA	#$02
	LDA	#$01
	STA	reqcmd		; cmdread

	LDA	#<reset
	STA	resetlo		; reset vector (low byte)
	LDA	#>reset-1
	STA	resethi		; reset vector (high byte)
	JSR	setpwrc		; set valid power-up check byte

	JSR	hddopendir	; ProRWTS2- open file and load first chunk
	LDA	#$04		; this is our cover art
	STA	ldrhi		; $400 - audio load


;****************************************************************
;*                    Main Playback Routine                     *
;****************************************************************
play	LDA	#$02
	STA	sizehi		; load $200/512 bytes
	JSR	hddrdwrpart	; load requested bytes from ProRWTS2
	BCS	exit1		; quit at end of file
	JSR	playaud		; play some audio

chkkey	LDA	kbd		; check for keypress
	BPL	play		; none! load another frame
	JMP	key		; handle keypresses

exit1	JMP	exit		; BCS can only jump +127 or -128 bytes


;****************************************************************
;*                       Keypress Handler                       *
;****************************************************************
key	BIT	strobe		; clear keyboard strobe

cover	CMP	#$43+$80	; "C" pressed? (show cover art)
	BEQ	cover1
	CMP	#$63+$80	; "c" pressed? (show cover art)
	BEQ	cover1
	JMP	rew		; no, check next key
cover1	BIT	hires		; self-modified!
	LDA	cover1+1
	EOR	#1		; toggle hires/lores
	STA	cover1+1
cover2	BIT	full
	LDA	cover2+1
	EOR	#1		; toggle full/mixed-mode graphics
	STA	cover2+1
	JMP	play

rew	CMP	#$08+$80	; left arrow key pressed?
	BNE	fastf		; no, check next key
	LDX	treeidx
	BEQ	play		; if tree index is already 0 don't rewind
	DEX
	BEQ	rew1		; if it's 1, decrement 1
	DEX			; otherwise decrement 2
rew1	STX	treeidx
	JMP	reset1		; restart playback using reset routine

fastf	CMP	#$15+$80	; right arrow key pressed?
	BNE	pause		; no, check next key
	INC	treeidx		; increment tree index
	JMP	reset1		; restart playback using reset routine

pause	CMP	#$20+$80	; space bar pressed?
	BNE	esc		; no, check next key
pauselp	LDA	kbd		; check for keypress
	BPL	pauselp		; nothing yet
	CMP	#$1B+$80	; escape key pressed while paused?
	BEQ	exit2		; goodbye
	CMP	#$20+$80	; space bar pressed again?
	BEQ	nopause		; yes, start playing again
	BIT	strobe		; any other key, clear strobe
	JMP	pauselp 	; just keep checking
nopause BIT	strobe		; clear keyboard strobe
	JMP	play		; start playing again

esc	CMP	#$1B+$80	; escape key pressed?
	BEQ	exit2
	JMP	play		; no, do next frame
exit2	JMP	exit		; BCS can only jump +127 or -128 bytes


;****************************************************************
;*                    Control-Reset Handler                     *
;****************************************************************
reset	LDA	treeidx
	BEQ 	reset1		; already at the beginning, don't adjust
	DEC	treeidx		; play last section again
reset1	LDA	#$00		; (rewind/ff jumps here)
	STA	entries		; clear directory entries
	LDA	#$02
	STA	sizehi		; $200/512
	JSR	hddrdwrpart	; load requested bytes from ProRWTS2
	BCS	exit3		; quit at end of file
	JMP	play		; resume playing
exit3	JMP	exit		; BCS can only jump +127 or -128 bytes


;****************************************************************
;*                  Emulator-specific Routines                  *
;****************************************************************
; fixes for Virtual ][ and Sweet16 playback problems
; related to speed of load from hard disk image
emutest	LDX	#$FF		; test floating bus 255 times
	LDA	#$00
	STA	emucnt		; zero out count of positive tests
emu1	STA	bus		; tickle Sweet16
	LDA	bus		; Load value from bus
	CMP	#$00		; Virtual ][? (always returns $00)
	BEQ	emu3
	CMP	#$16		; Sweet16? (returns $16 when tickled, $30 otherwise)
	BEQ	emu3
emu2	DEX			; Decrement test count
	CPX	#$00
	BEQ	emu4		; Done with 255 tests yet?
	JMP	emu1		; If not, keep going
emu3	INC	emucnt		; Found potential emulator, increment count
	JMP	emu2
emu4	LDA	emucnt		; Load counts
	CMP	#$FF		; 255 tests of 255 runs positive for emulation?
	BEQ	emufix		; If yes, patch the code
	RTS			; Otherwise, just exit. We're on "normal" "hardware".

emufix	LDA	#$00		; if we're on an emulator, don't add extra
	STA	audfix+1	; sync bytes to audio player
	RTS


;****************************************************************
;*                    //gs-specific routines                    *
;****************************************************************
testgs	SEC
	JSR	gs		; does RTS on //e, clears carry on //gs
	BCC	setgs		; Do we have a //gs?
	CLC
	RTS			; not a //gs, just exit

setgs	LDA	#$00		; change some //gs-specific settings
	STA	$C034		; turn border color black
	LDA	$C036 		; read Speed register (bit 7 is speed control)
	ORA	#%10000000	; Force bit 7 on (fast speed)
	EOR	#%10000000	; now turn it off (normal speed)
	STA	$C036		; sets processor speed to normal
	RTS


;****************************************************************
;*                        Audio playback                        *
;****************************************************************
playaud				; BTC audio player core by Oliver Schmidt
	LDA	#$04
	STA	btc_hi		; first page of audio to play $400
	LDA	#$00
	STA	btc_lo
	LDX	#$02		; play $02 page ($200/512 bytes) of data
audfix	LDY	#$19		; byte offset within current page
				; skip 25 bytes to sync load time on real hardware

 ; loop here as long as BITs are [F]alse (aka 0)
F_NX	NOP			; 2 2
	NOP			; 2 2
	NOP			; 2 2
	BIT	$00		; 3 3
F_RD	LDA	(btc_lo),y	; 5 5 5
	ASL			; 2 2 2
	BCS	T_1_SW		; 2/3 2
	NOP			; 2 2
	NOP			; 2 2
	NOP			; 2 2
	NOP			; 2 2
F_1	JSR	delay		; 6 (+13) 19
	ASL			; 2 2 = 31
	BCS	T_2_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
F_2	JSR	delay		; 6 (+13)
	ASL			; 2
	BCS	T_3_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
F_3	JSR	delay		; 6 (+13)
	ASL			; 2
	BCS	T_4_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
F_4	JSR	delay		; 6 (+13)
	ASL			; 2
	BCS	T_5_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
F_5	JSR	delay		; 6 (+13)
	ASL			; 2
	BCS	T_6_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
F_6	JSR	delay		; 6 (+13)
	ASL			; 2
	BCS	T_7_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
F_7	JSR	delay		; 6 (+13)
	ASL			; 2
	BCS	T_8_SW		; 2/3 2 2
	NOP			; 2 2 2
	NOP			; 2 2 2
	NOP			; 2 2 2
	NOP			; 2 2 2
F_8	INY			; 2 2 2
	BNE	F_NX		; 2/3 3 = 31 2
	INC	btc_hi		; 5 5
	DEX			; 2 2
	BNE	F_RD		; 2/3 3 = 31
	RTS
				; click speaker on transitions
T_1_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [1]
	BCS	T_1		; 3 (always)
T_2_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [2]
	BCS	T_2		; 3 (always)
T_3_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [3]
	BCS	T_3		; 3 (always)
T_4_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [4]
	BCS	T_4		; 3 (always)
T_5_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [5]
	BCS	T_5		; 3 (always)
T_6_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [6]
	BCS	T_6		; 3 (always)
T_7_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [7]
	BCS	T_7		; 3 (always)
T_8_SW	STA	spkr		; 4 [SW]itch to [T]rue on BIT [8]
	BCS	T_8		; 3 (always)

F_1_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [1]
	BCC	F_1		; 3 (always)
F_2_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [2]
	BCC	F_2		; 3 (always)
F_3_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [3]
	BCC	F_3		; 3 (always)
F_4_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [4]
	BCC	F_4		; 3 (always)
F_5_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [5]
	BCC	F_5		; 3 (always)
F_6_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [6]
	BCC	F_6		; 3 (always)
F_7_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [7]
	BCC	F_7		; 3 (always)
F_8_SW	STA	spkr		; 4 [SW]itch to [F]alse on BIT [8]
	BCC	F_8		; 3 (always)

 ; loop here as long as BITs are [T]rue (aka 1)
T_NX	NOP			; 2
	NOP			; 2
	NOP			; 2
	BIT	$00		; 3
T_RD	LDA	(btc_lo),y		; 5
	ASL			; 2
	BCC	F_1_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_1	JSR	delay		; 6 (+13)
	ASL			; 2
	BCC	F_2_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_2	JSR	delay		; 6 (+13)
	ASL			; 2
	BCC	F_3_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_3	JSR	delay		; 6 (+13)
	ASL			; 2
	BCC	F_4_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_4	JSR	delay		; 6 (+13)
	ASL			; 2
	BCC	F_5_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_5	JSR	delay		; 6 (+13)
	ASL			; 2
	BCC	F_6_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_6	JSR	delay		; 6 (+13)
	ASL			; 2
	BCC	F_7_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_7	JSR	delay		; 6 (+13)
	ASL			; 2
	BCC	F_8_SW		; 2/3
	NOP			; 2
	NOP			; 2
	NOP			; 2
	NOP			; 2
T_8	INY			; 2
	BNE	T_NX		; 2/3
	INC	btc_hi		; 5
	DEX			; 2
	BNE	T_RD		; 2/3
	RTS

delay	STX	$06D0		; 4 - displays current playing page
	BIT	$00		; 3
	RTS			; 6 = 13


;****************************************************************
;*                           Goodbye!                           *
;****************************************************************
exit	STA	strobe		; clear keyboard strobe
	JSR	text		; set text mode
	JSR	home		; clear text screen
	INC	pwrup		; invalidate power-up byte

	JSR	mli
	!byte	$CC		; close audio file
	!word	close_parms	; pointer to parameter table

	JSR	mli
	!byte	$65		; exit using ProDOS QUIT
	!word	quit_parms	; pointer to parameter table

close_parms			; bd70 - CC close file parameters
	!byte	1		; always 1
	!byte	0		; file ref number. 0=close all open files

quit_parms
	!byte	$04		; number of parameters is 4 
	!fill	6,0		; two are words = 6 bytes total

info	!text	"C=COVER ART, SPACE=PAUSE, ESC=EXIT. .FM."

}
