; Silia 8086 3-Unit Cold-Storage Temperature Monitor & Alarm
; Processor: Intel 8086 (Minimum Mode)
; Clock:     Simulated at 500 kHz CPU / 25 kHz PCLK_2M5 (low CPU load);
;            delays & PIT divisors tuned for 500 kHz CPU / 25 kHz PIT.
; Compiler:  MASM 6.14 (ml.exe /c /Zd /Zi + link16.exe /CODEVIEW)
;
; Main Features:
; - 3-channel temperature monitoring (Unit 1: +2..+8 C, Unit 2: +1..+4 C,
;   Unit 3: -20..0 C) with hysteresis (on >= thigh, off <= max(thigh-2, tlow)).
; - Door open detection, configurable alarm grace timer, and audible/visual
;   alerts with acknowledge silence.
; - DS12887 RTC timekeeping and NVRAM storage for configuration and circular
;   excursion logs (up to 12 records).
; - 20x4 LCD UI with live status, min/max/duration stats, PIN-protected admin
;   menu, log viewer, and threshold editor.

        .8086

; ports (74LS138, 80h-BFh)
ppi1_pa     equ 080h    ; pa0..3=kpd, pa4=da, pa5=/ack
ppi1_pb     equ 082h    ; lcd data
ppi1_pc     equ 084h    ; pc0=rs, pc1=e, pc3=buzz, pc4..6=g/y/r
ppi1_ctrl   equ 086h

adc1_port   equ 088h    ; unit 1 (+2..+8 c)
adc2_port   equ 0b0h    ; unit 2 (+1..+4 c)
adc3_port   equ 0b8h    ; unit 3 (-20..0 c, -30 offset)

pit_c0      equ 090h    ; 25 khz / 250 = 100 hz (mode 3)
pit_c1      equ 092h    ; 100 hz / 4 = 25 hz -> ir1 (mode 3, sw /25 = 1 hz)
pit_c2      equ 094h    ; mode 0 count 1 -> steady high out2 for dc buz1
pit_ctrl    equ 096h

pic_cmd     equ 098h    ; icw4=01h, specific eoi 60h-63h
pic_data    equ 09ah    ; vectors 20h-23h (ir0..ir3)

rtc_idx     equ 0a0h    ; ds12887 index (as)
rtc_data    equ 0a2h    ; ds12887 data (/cs)

ppi2_pa     equ 0a8h    ; pa0..2=doors (1=open)
ppi2_pb     equ 0aah    ; pb0..2=cooling relays (1=on)
ppi2_pc     equ 0ach    ; pc0..2=unit alarm leds
ppi2_ctrl   equ 0aeh

; consts
lcd_rs      equ 01h
lcd_e       equ 02h
buzz_bit    equ 08h
led_grn     equ 10h
led_yel     equ 20h
led_red     equ 40h

nvram_cfg   equ 00eh
nvram_log   equ 020h
max_logs    equ 12

ui_live     equ 0
ui_pin      equ 1
ui_menu     equ 2
ui_logs     equ 3
ui_edit     equ 4

; reserve 00000h-003FFh so data/code/stack stay clear of the IVT
ivt_resv segment para public 'ivt'
        db 1024 dup(0)
ivt_resv ends

data    segment public 'data'

tcurr       db 5, 2, -10
tmin        db 127, 127, 127
tmax        db -55, -55, -55
tcool_on    db 8, 4, 0
tcool_off   db 6, 2, -2

excur_flag  db 0, 0, 0
door_open   db 0, 0, 0
alarm_act   db 0, 0, 0
logged_flg  db 0, 0, 0
need_log    db 0, 0, 0
grace_cnt   db 0, 0, 0
        even
out_secs    dw 0, 0, 0

; nvram config mirror (0eh-1fh = 18b cfg; 20h-7fh = 12 x 8b logs)
cfg_magic0  db 'S'
cfg_magic1  db 'I'
grace_lim   db 10
user_pin    db '1','2','3','4'
log_head    db 0
log_count   db 0
tlow        db 2, 1, -20
thigh       db 8, 4, 0
cfg_rsvd    db 0, 0, 0

; ints, adc, and ui flags
adc_chan    db 0
adc_busy    db 0
tick_25hz   db 25
flag_1hz    db 0
ack_silence db 0
ack_prev    db 20h
ack_dirty   db 0
adc_valid   db 0, 0, 0
relay_mask  db 0
ppi1_pc_shd db 0
ui_mode     db ui_live
prev_ui_md  db ui_live
stat_page   db 0
log_view_ix db 0
edit_unit   db 0
ui_dirty    db 0
door_dirty  db 0
door_prev   db 0
pin_err_cnt db 0
edit_lo_tmp db 0
edit_hi_tmp db 0

key_buf     db 16 dup(0)
key_head    db 0
key_tail    db 0

pin_buf     db 4 dup(0)
pin_len     db 0

rtc_sec     db 0
rtc_min     db 0
rtc_hr      db 0
rtc_day     db 1
rtc_mon     db 1

cfg_dflt    db 'S','I',10,'1','2','3','4',0,0,2,1,-20,8,4,0,0,0,0

kpd_map     db '1','2','3',0
            db '4','5','6',0
            db '7','8','9',0
            db '*','0','#',0

str_boot1   db 'SILIA 8086 MONITOR  ',0
str_boot2   db '3-UNIT COLD STORAGE ',0
str_pin_hdr db 'ADMIN ACCESS - PIN: ',0
str_pin_bad db 'ACCESS DENIED!      ',0
str_menu1   db '1:LOGS  2:RST LOG/AL',0
str_menu2   db '3:LIMITS    *:EXIT  ',0
str_nologs  db 'NO EXCURSION LOGS   ',0
str_log_ft  db '#:NEXT      *:BACK  ',0
str_edit_h  db '1/2:LO-/+  3/4:HI-/+',0
str_edit_f  db '#:SAVE+NEXT  *:BACK ',0
str_live_ft db '  *PIN #STAT',0
str_nosamp  db '---C/---C',0
str_blank20 db '                    ',0

tag_alm     db 'ALM',0
tag_dor     db 'DOR',0
tag_exc     db 'EXC',0
tag_ok      db 'OK ',0
tag_tmp     db 'TMP',0
tag_dash    db '---',0
tag_ron     db ' R:ON ',0
tag_roff    db ' R:OFF',0
tag_lo      db ' LO:',0
tag_hi      db ' HI:',0

adc_ports   db adc1_port, adc2_port, adc3_port
line_addrs  db 080h, 0c0h, 094h, 0d4h
log_rec     db 8 dup(0)

data    ends

code    segment public 'code'
        assume cs:code, ds:data, ss:stack

start:
        cli
        cld
        mov ax, data
        mov ds, ax
        mov es, ax

        ; mask tanan interrupts una
        mov al, 13h
        out pic_cmd, al
        mov al, 20h
        out pic_data, al
        mov al, 01h
        out pic_data, al
        mov al, 0ffh
        out pic_data, al

        call delay_short
        mov al, 90h
        out ppi1_ctrl, al
        nop
        out ppi2_ctrl, al
        nop

        xor al, al
        out ppi1_pc, al
        out ppi2_pb, al
        out ppi2_pc, al
        mov ppi1_pc_shd, al

        ; pit c2 steady high para sa buzzer
        ; mode 0 count 1 -> out2 stays high so pc3 gates clean dc to buz1
        mov al, 0b0h
        out pit_ctrl, al
        mov al, 01h
        out pit_c2, al
        mov al, 00h
        out pit_c2, al

        call lcd_init
        mov al, 080h
        call lcd_cmd
        mov si, offset str_boot1
        call lcd_puts
        mov al, 0c0h
        call lcd_cmd
        mov si, offset str_boot2
        call lcd_puts

        ; rtc settle
        mov cx, 3
rtc_por_lp:
        call delay_long
        loop rtc_por_lp
        call rtc_init_cfg
        call rtc_read_time
        call sync_cool_limits

        xor ax, ax
        mov es, ax
        xor di, di
        mov cx, 256
ivt_fill_lp:
        mov word ptr es:[di], offset isr_dummy
        mov word ptr es:[di+2], cs
        add di, 4
        loop ivt_fill_lp

        mov di, 20h * 4
        mov word ptr es:[di], offset isr_ir0_adc
        mov word ptr es:[di+2], cs
        mov word ptr es:[di+4], offset isr_ir1_1hz
        mov word ptr es:[di+6], cs
        mov word ptr es:[di+8], offset isr_ir2_door
        mov word ptr es:[di+10], cs
        mov word ptr es:[di+12], offset isr_ir3_keypad
        mov word ptr es:[di+14], cs
        
        ; restore es to data segment
        mov ax, data
        mov es, ax

        ; dummy read para maclear stuck /intr
        in al, adc1_port
        in al, adc2_port
        in al, adc3_port

        ; PIT C0 = 100 Hz, PIT C1 = 25 Hz (40 ms tick). ayaw usba, sakto na ni
        ; mode 3 avoids proteus 8253a mode 2 n+1 drift; init late to avoid boot tick
        mov al, 36h
        out pit_ctrl, al
        mov al, 0fah
        out pit_c0, al
        mov al, 00h
        out pit_c0, al

        mov al, 76h
        out pit_ctrl, al
        mov al, 04h
        out pit_c1, al
        mov al, 00h
        out pit_c1, al

        mov al, 0f0h
        out pic_data, al

        in al, ppi1_pa
        and al, 20h
        mov ack_prev, al
        in al, ppi2_pa
        and al, 07h
        mov door_prev, al
        call update_doors
        call update_relays
        call update_outputs

        mov adc_chan, 0
        mov adc_busy, 1
        out adc1_port, al

        sti

; --- main loop ---
main_loop:
        cmp ack_dirty, 0
        je skip_ack_imm
        mov ack_dirty, 0
        call update_outputs
skip_ack_imm:

        cmp door_dirty, 0
        je skip_door_imm
        mov door_dirty, 0
        call update_outputs
        mov ui_dirty, 1
skip_door_imm:

        call process_keypad

        cmp flag_1hz, 0
        je chk_ui_dirty
        mov flag_1hz, 0

        cmp pin_err_cnt, 0
        je no_pin_err_tick
        dec pin_err_cnt
        jnz no_pin_err_tick
        mov ui_mode, ui_live
no_pin_err_tick:

        pushf
        cli
        mov al, adc_busy
        or al, adc_chan
        jz adc_kick_ok
        in al, adc1_port    ; kick balik kung ni-hang ang adc
        in al, adc2_port
        in al, adc3_port
adc_kick_ok:
        mov adc_chan, 0
        mov adc_busy, 1
        out adc1_port, al
        popf

        call update_relays
        call update_outputs
        call process_nvram_logs
        call rtc_read_time
        mov ui_dirty, 0
        call refresh_lcd
        jmp main_loop

chk_ui_dirty:
        cmp ui_dirty, 0
        je chk_idle_hlt
        mov ui_dirty, 0
        call refresh_lcd
        jmp main_loop

chk_idle_hlt:
        ; matug og way gibuhat => less cpu strain
        cli
        mov al, door_dirty
        or al, ack_dirty
        or al, flag_1hz
        or al, ui_dirty
        jnz wake_now
        mov al, key_tail
        cmp al, key_head
        jne wake_now
        sti
        hlt
        jmp main_loop
wake_now:
        sti
        jmp main_loop

; --- ISRs ---
isr_dummy proc far
        push ax
        mov al, 0bh
        out pic_cmd, al
        in al, pic_cmd
        or al, al
        jz dummy_ret
        mov al, 20h
        out pic_cmd, al
dummy_ret:
        pop ax
        iret
isr_dummy endp

isr_ir0_adc proc far
        push ax
        push bx
        push dx
        push ds

        mov ax, data
        mov ds, ax

        xor bh, bh
        mov bl, adc_chan
        cmp bl, 2
        ja adc_done

        mov dl, adc_ports[bx]
        xor dh, dh
        in al, dx

        ; unit 3 naay -30C offset para maresolve nani
        cmp bl, 2
        jne adc_clamp_pos
        cmp al, 129
        jbe adc_u3_sub
        mov al, 129
adc_u3_sub:
        sub al, 30
        jmp adc_store
adc_clamp_pos:
        cmp al, 127
        jbe adc_store
        mov al, 127
adc_store:
        mov tcurr[bx], al
        cmp adc_valid[bx], 0
        jne adc_have
        mov adc_valid[bx], 1
        mov tmin[bx], al
        mov tmax[bx], al
adc_have:
        cmp al, tmin[bx]
        jge chk_tmax
        mov tmin[bx], al
chk_tmax:
        cmp al, tmax[bx]
        jle chk_range
        mov tmax[bx], al
chk_range:
        cmp al, tlow[bx]
        jl set_excur
        cmp al, thigh[bx]
        jg set_excur
        mov excur_flag[bx], 0
        jmp next_adc
set_excur:
        mov excur_flag[bx], 1

next_adc:
        inc bl
        cmp bl, 3
        jae adc_done
        mov adc_chan, bl
        mov dl, adc_ports[bx]
        xor dh, dh
        out dx, al
        jmp adc_eoi

adc_done:
        mov adc_chan, 0
        mov adc_busy, 0
adc_eoi:
        mov al, 60h
        out pic_cmd, al

        pop ds
        pop dx
        pop bx
        pop ax
        iret
isr_ir0_adc endp

; 25Hz tick (40ms), diri pud ipoll ang ack ug door para di ma-miss. Idouble check lng
; verified: sets ack_dirty/door_dirty only; foreground updates ppi1_pc_shd (no race)
isr_ir1_1hz proc far
        push ax
        push bx
        push cx
        push dx
        push si
        push ds

        mov ax, data
        mov ds, ax

        in al, ppi1_pa
        and al, 20h
        mov ah, ack_prev
        mov ack_prev, al
        or al, al
        jnz ir1_chk_door
        or ah, ah
        jz ir1_chk_door
        mov al, alarm_act[0]
        or al, alarm_act[1]
        or al, alarm_act[2]
        jz ir1_chk_door
        cmp ack_silence, 0
        jne ir1_chk_door
        mov ack_silence, 1
        mov ack_dirty, 1

ir1_chk_door:
        in al, ppi2_pa
        and al, 07h
        cmp al, door_prev
        je ir1_chk_1hz
        mov door_prev, al
        call update_doors
        mov door_dirty, 1

        xor bx, bx
ir1_dclr_lp:
        mov al, excur_flag[bx]
        or al, door_open[bx]
        jnz ir1_dclr_nxt
        mov grace_cnt[bx], 0
        mov alarm_act[bx], 0
        mov logged_flg[bx], 0
ir1_dclr_nxt:
        inc bx
        cmp bx, 3
        jb ir1_dclr_lp

        mov al, alarm_act[0]
        or al, alarm_act[1]
        or al, alarm_act[2]
        jnz ir1_chk_1hz
        mov ack_silence, 0

ir1_chk_1hz:
        dec tick_25hz
        jz ir1_do_1hz
        jmp ir1_eoi
ir1_do_1hz:
        mov tick_25hz, 25
        mov flag_1hz, 1

        xor bx, bx
        mov cx, 3
tick_loop:
        mov al, excur_flag[bx]
        or al, door_open[bx]
        jz unit_ok
        jmp unit_fault_cnt

unit_ok:
        mov grace_cnt[bx], 0
        mov alarm_act[bx], 0
        mov logged_flg[bx], 0
        jmp tick_next

unit_fault_cnt:
        mov al, grace_cnt[bx]
        cmp al, grace_lim
        jae latch_alarm
        inc al
        mov grace_cnt[bx], al
        cmp al, grace_lim
        jb tick_next
latch_alarm:
        cmp alarm_act[bx], 0
        jne already_latched
        mov ack_silence, 0
already_latched:
        mov alarm_act[bx], 1
        cmp logged_flg[bx], 0
        jne tick_next
        mov al, 0
        cmp excur_flag[bx], 0
        je nl_cause_dor
        or al, 10h
nl_cause_dor:
        cmp door_open[bx], 0
        je nl_cause_set
        or al, 20h
nl_cause_set:
        mov need_log[bx], al

tick_next:
        inc bx
        loop tick_loop

        mov al, alarm_act[0]
        or al, alarm_act[1]
        or al, alarm_act[2]
        jnz ir1_do_outsec
        mov ack_silence, 0

ir1_do_outsec:
        xor bx, bx
        xor si, si
        mov cx, 3
outsec_lp:
        mov al, excur_flag[bx]
        or al, door_open[bx]
        jz outsec_nxt
        cmp out_secs[si], 5999
        jae outsec_nxt
        inc out_secs[si]
outsec_nxt:
        inc bx
        add si, 2
        loop outsec_lp

ir1_eoi:
        mov al, 61h
        out pic_cmd, al

        pop ds
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        iret
isr_ir1_1hz endp

; door open intr
isr_ir2_door proc far
        push ax
        push ds

        mov ax, data
        mov ds, ax

        in al, ppi2_pa
        and al, 07h
        mov door_prev, al
        call update_doors
        mov door_dirty, 1

        mov al, 62h
        out pic_cmd, al

        pop ds
        pop ax
        iret
isr_ir2_door endp

isr_ir3_keypad proc far
        push ax
        push bx
        push cx
        push ds

        mov ax, data
        mov ds, ax

        in al, ppi1_pa
        and al, 0fh
        xor bh, bh
        mov bl, al
        mov al, kpd_map[bx]
        or al, al
        jz kpd_eoi

        mov ah, al
        mov bl, key_head
        mov cl, bl
        inc cl
        and cl, 0fh
        cmp cl, key_tail
        je kpd_eoi
        xor bh, bh
        mov key_buf[bx], ah
        mov key_head, cl

kpd_eoi:
        mov al, 63h
        out pic_cmd, al

        pop ds
        pop cx
        pop bx
        pop ax
        iret
isr_ir3_keypad endp

; --- logic & outputs ---
sync_cool_limits proc near
        push ax
        push bx
        xor bx, bx
scl_lp:
        mov al, thigh[bx]
        mov tcool_on[bx], al
        sub al, 2
        cmp al, tlow[bx]
        jge scl_off_ok
        mov al, tlow[bx]
scl_off_ok:
        mov tcool_off[bx], al
        inc bx
        cmp bx, 3
        jb scl_lp
        pop bx
        pop ax
        ret
sync_cool_limits endp

update_doors proc near
        push bx
        mov bl, al
        and al, 01h
        mov door_open[0], al
        mov al, bl
        shr al, 1
        and al, 01h
        mov door_open[1], al
        mov al, bl
        shr al, 1
        shr al, 1
        and al, 01h
        mov door_open[2], al
        pop bx
        ret
update_doors endp

update_relays proc near
        push ax
        push bx
        push cx

        mov ah, relay_mask
        xor bx, bx
        mov cl, 1
        mov ch, 3
rly_loop:
        mov al, tcurr[bx]
        cmp al, tcool_on[bx]
        jl rly_chk_off
        or ah, cl
        jmp rly_next
rly_chk_off:
        cmp al, tcool_off[bx]
        jg rly_next
        mov al, cl
        not al
        and ah, al
rly_next:
        shl cl, 1
        inc bx
        dec ch
        jnz rly_loop

        mov relay_mask, ah
        mov al, ah
        out ppi2_pb, al

        pop cx
        pop bx
        pop ax
        ret
update_relays endp

update_outputs proc near
        push ax
        push bx
        push cx

        xor al, al
        mov cl, 1
        xor bx, bx
led_u_lp:
        mov ah, excur_flag[bx]
        or ah, door_open[bx]
        or ah, alarm_act[bx]
        jz led_u_nxt
        or al, cl
led_u_nxt:
        shl cl, 1
        inc bx
        cmp bx, 3
        jb led_u_lp
        out ppi2_pc, al

        ; ayaw hilabti ang pc0..1 kay lcd rs/e na, tenks
        mov al, ppi1_pc_shd
        and al, 03h

        mov bl, alarm_act[0]
        or bl, alarm_act[1]
        or bl, alarm_act[2]
        jnz sys_red

        mov bl, excur_flag[0]
        or bl, excur_flag[1]
        or bl, excur_flag[2]
        or bl, door_open[0]
        or bl, door_open[1]
        or bl, door_open[2]
        jnz sys_yel

        or al, led_grn
        jmp write_pc

sys_yel:
        or al, led_yel
        jmp write_pc

sys_red:
        or al, led_red
        cmp ack_silence, 0
        jne write_pc
        or al, buzz_bit

write_pc:
        mov ppi1_pc_shd, al
        out ppi1_pc, al

        pop cx
        pop bx
        pop ax
        ret
update_outputs endp

; --- ds12887 rtc / nvram ---
rtc_read_reg proc near
        pushf
        cli
        out rtc_idx, al
        nop
        nop
        in al, rtc_data
        popf
        ret
rtc_read_reg endp

rtc_write_reg proc near
        pushf
        cli
        xchg al, ah
        out rtc_idx, al
        nop
        nop
        xchg al, ah
        out rtc_data, al
        popf
        ret
rtc_write_reg endp

rtc_wait_uip proc near
        push ax
        push cx
        mov cx, 2000
wait_uip_lp:
        mov al, 0ah
        call rtc_read_reg
        test al, 80h
        loopnz wait_uip_lp
        pop cx
        pop ax
        ret
rtc_wait_uip endp

; convert al (0..99) to packed bcd in al (preserves ah, bx, cx)
bin_to_bcd proc near
        push bx
        push cx
        mov ch, ah
        cmp al, 99
        jbe b2b_ok
        mov al, 99
b2b_ok:
        xor ah, ah
        mov bl, 10
        div bl
        mov cl, 4
        shl al, cl
        or al, ah
        mov ah, ch
        pop cx
        pop bx
        ret
bin_to_bcd endp

rtc_read_time proc near
        push ax
        push cx
        mov cx, 4
rrt_retry:
        call rtc_wait_uip
        pushf
        cli
        mov al, 0ah
        call rtc_read_reg
        test al, 80h
        jz rrt_read
        popf
        loop rrt_retry
        pushf
        cli
rrt_read:
        mov al, 00h
        call rtc_read_reg
        mov rtc_sec, al
        mov al, 02h
        call rtc_read_reg
        mov rtc_min, al
        mov al, 04h
        call rtc_read_reg
        mov rtc_hr, al
        mov al, 07h
        call rtc_read_reg
        mov rtc_day, al
        mov al, 08h
        call rtc_read_reg
        mov rtc_mon, al
        popf
        pop cx
        pop ax
        ret
rtc_read_time endp

; force 24h bcd format sa ds12887 para di magkagubot ang oras
; set reg 0bh=82h (set=1, 24h bcd) before writing converted regs, then 02h
rtc_init_cfg proc near
        push ax
        push bx
        push cx

        mov ah, 0ah
        mov al, 20h
        call rtc_write_reg
        call rtc_wait_uip

        mov al, 0bh
        call rtc_read_reg
        mov bl, al

        or al, 80h
        mov ah, 0bh
        call rtc_write_reg

        test bl, 04h
        jnz rtc_conv_bin

        mov al, 04h
        call rtc_read_reg
        test bl, 02h
        jz rtc_bcd_12h
        test al, 80h
        jz rtc_mode_24bcd
        jmp rtc_bcd_pm

rtc_bcd_12h:
        test al, 80h
        jnz rtc_bcd_pm
        cmp al, 12h
        jne rtc_mode_24bcd
        xor al, al
        jmp rtc_wr_hr

rtc_bcd_pm:
        and al, 7fh
        cmp al, 12h
        je rtc_wr_hr
        clc
        add al, 12h
        daa
rtc_wr_hr:
        mov bh, al
        mov ah, 0bh
        mov al, 82h
        call rtc_write_reg
        mov ah, 04h
        mov al, bh
        call rtc_write_reg
        jmp rtc_mode_24bcd

rtc_conv_bin:
        mov al, 00h
        call rtc_read_reg
        call bin_to_bcd
        mov log_rec[0], al

        mov al, 02h
        call rtc_read_reg
        call bin_to_bcd
        mov log_rec[1], al

        mov al, 07h
        call rtc_read_reg
        call bin_to_bcd
        mov log_rec[2], al

        mov al, 08h
        call rtc_read_reg
        call bin_to_bcd
        mov log_rec[3], al

        mov al, 09h
        call rtc_read_reg
        call bin_to_bcd
        mov log_rec[4], al

        mov al, 04h
        call rtc_read_reg
        test bl, 02h
        jz rtc_bin_12h
        test al, 80h
        jz rtc_bin_hr_bcd
        jmp rtc_bin_pm
rtc_bin_12h:
        test al, 80h
        jnz rtc_bin_pm
        cmp al, 12
        jne rtc_bin_hr_bcd
        xor al, al
        jmp rtc_bin_hr_bcd
rtc_bin_pm:
        and al, 7fh
        cmp al, 12
        je rtc_bin_hr_bcd
        add al, 12
rtc_bin_hr_bcd:
        call bin_to_bcd
        mov log_rec[5], al

        mov ah, 0bh
        mov al, 82h
        call rtc_write_reg

        mov ah, 00h
        mov al, log_rec[0]
        call rtc_write_reg
        mov ah, 02h
        mov al, log_rec[1]
        call rtc_write_reg
        mov ah, 07h
        mov al, log_rec[2]
        call rtc_write_reg
        mov ah, 08h
        mov al, log_rec[3]
        call rtc_write_reg
        mov ah, 09h
        mov al, log_rec[4]
        call rtc_write_reg
        mov ah, 04h
        mov al, log_rec[5]
        call rtc_write_reg

rtc_mode_24bcd:
        mov ah, 0bh
        mov al, 02h
        call rtc_write_reg

        mov al, nvram_cfg
        call rtc_read_reg
        cmp al, 'S'
        jne cfg_defaults
        mov al, nvram_cfg + 1
        call rtc_read_reg
        cmp al, 'I'
        jne cfg_defaults

        xor bx, bx
        mov cx, 18
cfg_rd_lp:
        mov al, nvram_cfg
        add al, bl
        call rtc_read_reg
        mov cfg_magic0[bx], al
        inc bx
        loop cfg_rd_lp

        cmp log_head, max_logs
        jb cfg_hd_ok
        mov log_head, 0
cfg_hd_ok:
        cmp log_count, max_logs
        jbe cfg_chk
        mov log_count, max_logs
cfg_chk:
        call nvram_bounds_check
        jnc cfg_done
        push si
        push di
        mov si, offset cfg_dflt
        mov di, offset cfg_magic0
        mov cx, 18
        rep movsb
        pop di
        pop si

cfg_defaults:
        call rtc_save_cfg
cfg_done:
        pop cx
        pop bx
        pop ax
        ret
rtc_init_cfg endp

nvram_bounds_check proc near
        push bx
        cmp grace_lim, 1
        jb nbc_bad
        xor bx, bx
nbc_lp:
        mov al, tlow[bx]
        cmp al, -55
        jl nbc_bad
        cmp al, thigh[bx]
        jge nbc_bad
        cmp thigh[bx], 99
        jg nbc_bad
        inc bx
        cmp bx, 3
        jb nbc_lp
        clc
        pop bx
        ret
nbc_bad:
        stc
        pop bx
        ret
nvram_bounds_check endp

rtc_save_cfg proc near
        push ax
        push bx
        push cx
        xor bx, bx
        mov cx, 18
cfg_wr_lp:
        mov ah, nvram_cfg
        add ah, bl
        mov al, cfg_magic0[bx]
        call rtc_write_reg
        inc bx
        loop cfg_wr_lp
        pop cx
        pop bx
        pop ax
        ret
rtc_save_cfg endp

process_nvram_logs proc near
        push ax
        push bx
        push cx
        push dx

        xor bx, bx
nlog_loop:
        cmp need_log[bx], 0
        je nlog_next

        pushf
        cli
        mov dh, need_log[bx]
        mov need_log[bx], 0
        mov logged_flg[bx], 1
        popf

        call rtc_read_time

        mov al, log_head
        mov cl, 3
        shl al, cl
        add al, nvram_log
        mov dl, al

        mov al, bl
        inc al
        or al, dh
        mov ah, dl
        call rtc_write_reg

        mov ah, dl
        inc ah
        mov al, tcurr[bx]
        call rtc_write_reg

        mov ah, dl
        add ah, 2
        mov al, rtc_hr
        call rtc_write_reg

        mov ah, dl
        add ah, 3
        mov al, rtc_min
        call rtc_write_reg

        mov ah, dl
        add ah, 4
        mov al, rtc_sec
        call rtc_write_reg

        mov ah, dl
        add ah, 5
        mov al, rtc_mon
        call rtc_write_reg

        mov ah, dl
        add ah, 6
        mov al, rtc_day
        call rtc_write_reg

        mov ah, dl
        add ah, 7
        mov al, grace_lim
        call rtc_write_reg

        mov al, log_head
        inc al
        cmp al, max_logs
        jb nl_head_ok
        xor al, al
nl_head_ok:
        mov log_head, al
        cmp log_count, max_logs
        jae nl_save
        inc log_count
nl_save:
        call rtc_save_cfg

nlog_next:
        inc bx
        cmp bx, 3
        jb nlog_loop

        pop dx
        pop cx
        pop bx
        pop ax
        ret
process_nvram_logs endp

; --- keypad & menu ---
key_flush proc near
        push ax
        pushf
        cli
        mov al, key_head
        mov key_tail, al
        popf
        pop ax
        ret
key_flush endp

key_pop proc near
        push bx
        mov al, key_tail
        cmp al, key_head
        je kp_empty
        xor bh, bh
        mov bl, al
        mov al, key_buf[bx]
        inc bl
        and bl, 0fh
        mov key_tail, bl
        or bl, 1
        pop bx
        ret
kp_empty:
        xor ax, ax
        pop bx
        ret
key_pop endp

process_keypad proc near
        push ax
        push bx
        push si

pk_next:
        call key_pop
        jz pk_done_j

        cmp ui_mode, ui_live
        je mode_live
        cmp ui_mode, ui_pin
        je mode_pin
        cmp ui_mode, ui_menu
        je mode_menu
        cmp ui_mode, ui_logs
        je mode_logs
        jmp mode_edit

pk_done_j:
        jmp pk_done

mode_live:
        cmp al, '*'
        jne chk_hash
        mov ui_mode, ui_pin
        mov pin_len, 0
        mov pin_err_cnt, 0
        mov ui_dirty, 1
        jmp pk_next
chk_hash:
        cmp al, '#'
        jne pk_next
        inc stat_page
        and stat_page, 03h
        mov ui_dirty, 1
        jmp pk_next

mode_pin:
        cmp pin_err_cnt, 0
        jne pk_next
        cmp al, '*'
        je pin_cancel
        cmp al, '0'
        jb pk_next
        cmp al, '9'
        ja pk_next
        xor bh, bh
        mov bl, pin_len
        cmp bl, 4
        jae pk_next
        mov pin_buf[bx], al
        inc bl
        mov pin_len, bl
        mov ui_dirty, 1
        cmp bl, 4
        jb pk_next

        mov al, pin_buf[0]
        cmp al, user_pin[0]
        jne pin_fail
        mov al, pin_buf[1]
        cmp al, user_pin[1]
        jne pin_fail
        mov al, pin_buf[2]
        cmp al, user_pin[2]
        jne pin_fail
        mov al, pin_buf[3]
        cmp al, user_pin[3]
        jne pin_fail
        mov ui_mode, ui_menu
        mov ui_dirty, 1
        jmp pk_next
pin_fail:
        mov pin_len, 0
        mov pin_err_cnt, 2
        call key_flush
        mov ui_dirty, 1
        jmp pk_next
pin_cancel:
        mov pin_len, 0
        mov pin_err_cnt, 0
        mov ui_mode, ui_live
        mov ui_dirty, 1
        jmp pk_next

mode_menu:
        cmp al, '*'
        je menu_exit
        cmp al, '1'
        je menu_logs
        cmp al, '2'
        je menu_clr
        cmp al, '3'
        je menu_edit
        jmp pk_next
menu_logs:
        mov log_view_ix, 0
        mov ui_mode, ui_logs
        mov ui_dirty, 1
        jmp pk_next
menu_clr:
        mov log_head, 0
        mov log_count, 0
        call rtc_save_cfg
        pushf
        cli
        mov ack_silence, 1
        xor bx, bx
        xor si, si
clr_lp:
        mov alarm_act[bx], 0
        mov grace_cnt[bx], 0
        mov logged_flg[bx], 0
        mov need_log[bx], 0
        mov out_secs[si], 0
        mov al, tcurr[bx]
        mov tmin[bx], al
        mov tmax[bx], al
        inc bx
        add si, 2
        cmp bx, 3
        jb clr_lp
        popf
        call update_outputs
        mov ui_mode, ui_live
        mov ui_dirty, 1
        jmp pk_next
menu_edit:
        mov edit_unit, 0
        mov al, tlow[0]
        mov edit_lo_tmp, al
        mov al, thigh[0]
        mov edit_hi_tmp, al
        mov ui_mode, ui_edit
        mov ui_dirty, 1
        jmp pk_next
menu_exit:
        mov ui_mode, ui_live
        mov ui_dirty, 1
        jmp pk_next

mode_logs:
        cmp al, '*'
        je logs_exit
        cmp al, '#'
        jne ml_next
        cmp log_count, 0
        je ml_next
        inc log_view_ix
        mov al, log_view_ix
        cmp al, log_count
        jb ml_dirty
        mov log_view_ix, 0
ml_dirty:
        mov ui_dirty, 1
ml_next:
        jmp pk_next
logs_exit:
        mov ui_mode, ui_menu
        mov ui_dirty, 1
        jmp pk_next

mode_edit:
        xor bh, bh
        mov bl, edit_unit
        cmp al, '*'
        je edit_back
        cmp al, '#'
        je edit_save_nxt
        cmp al, '1'
        jne ed_chk2
        mov al, edit_lo_tmp
        cmp al, -55
        jle ed_next
        dec al
        mov edit_lo_tmp, al
        mov ui_dirty, 1
        jmp ed_next
ed_chk2:
        cmp al, '2'
        jne ed_chk3
        mov al, edit_lo_tmp
        inc al
        cmp al, edit_hi_tmp
        jge ed_next
        mov edit_lo_tmp, al
        mov ui_dirty, 1
        jmp ed_next
ed_chk3:
        cmp al, '3'
        jne ed_chk4
        mov al, edit_hi_tmp
        dec al
        cmp al, edit_lo_tmp
        jle ed_next
        mov edit_hi_tmp, al
        mov ui_dirty, 1
        jmp ed_next
ed_chk4:
        cmp al, '4'
        jne ed_next
        mov al, edit_hi_tmp
        cmp al, 99
        jge ed_next
        inc al
        mov edit_hi_tmp, al
        mov ui_dirty, 1
        jmp ed_next
edit_save_nxt:
        pushf
        cli
        mov al, edit_lo_tmp
        mov tlow[bx], al
        mov al, edit_hi_tmp
        mov thigh[bx], al
        call sync_cool_limits
        popf
        call rtc_save_cfg
        call update_relays
        inc edit_unit
        cmp edit_unit, 3
        jb ed_load_cur
        mov edit_unit, 0
ed_load_cur:
        xor bh, bh
        mov bl, edit_unit
        mov al, tlow[bx]
        mov edit_lo_tmp, al
        mov al, thigh[bx]
        mov edit_hi_tmp, al
        mov ui_dirty, 1
        jmp ed_next
edit_back:
        mov ui_mode, ui_menu
        mov ui_dirty, 1
ed_next:
        jmp pk_next

pk_done:
        pop si
        pop bx
        pop ax
        ret
process_keypad endp

; --- 20x4 lcd driver ---
delay_short proc near
        push cx
        mov cx, 2
ds_lp:  loop ds_lp
        pop cx
        ret
delay_short endp

delay_long proc near
        push cx
        mov cx, 250
dl_lp:  loop dl_lp
        pop cx
        ret
delay_long endp

lcd_pulse_e proc near
        push ax
        mov al, ppi1_pc_shd
        or al, lcd_e
        out ppi1_pc, al
        nop
        nop
        and al, not lcd_e
        out ppi1_pc, al
        pop ax
        ret
lcd_pulse_e endp

lcd_cmd proc near
        push ax
        mov ah, al
        mov al, ppi1_pc_shd
        and al, not lcd_rs
        mov ppi1_pc_shd, al
        out ppi1_pc, al
        mov al, ah
        out ppi1_pb, al
        call lcd_pulse_e
        call delay_short
        cmp ah, 02h
        ja lc_ret
        call delay_long
lc_ret:
        pop ax
        ret
lcd_cmd endp

lcd_data proc near
        push ax
        mov ah, al
        mov al, ppi1_pc_shd
        or al, lcd_rs
        mov ppi1_pc_shd, al
        out ppi1_pc, al
        mov al, ah
        out ppi1_pb, al
        call lcd_pulse_e
        call delay_short
        pop ax
        ret
lcd_data endp

lcd_puts proc near
        push ax
lp_lp:
        lodsb
        or al, al
        jz lp_end
        call lcd_data
        jmp lp_lp
lp_end:
        pop ax
        ret
lcd_puts endp

lcd_spaces proc near
        push ax
sp_lp:
        mov al, ' '
        call lcd_data
        loop sp_lp
        pop ax
        ret
lcd_spaces endp

lcd_init proc near
        call delay_long
        call delay_long
        call delay_long
        mov al, 38h
        call lcd_cmd
        call delay_long
        mov al, 38h
        call lcd_cmd
        call delay_long
        mov al, 38h
        call lcd_cmd
        mov al, 0ch
        call lcd_cmd
        mov al, 06h
        call lcd_cmd
        mov al, 01h
        call lcd_cmd
        call delay_long
        ret
lcd_init endp

lcd_put_temp proc near
        push ax
        push bx
        test al, 80h
        jz pt_pos
        neg al
        mov bl, al
        mov al, '-'
        call lcd_data
        jmp pt_dig
pt_pos:
        mov bl, al
        mov al, '+'
        call lcd_data
pt_dig:
        mov al, bl
        cmp al, 99
        jbe pt_ok
        mov al, 99
pt_ok:
        xor ah, ah
        mov bl, 10
        div bl
        add al, '0'
        call lcd_data
        mov al, ah
        add al, '0'
        call lcd_data
        mov al, 'C'
        call lcd_data
        pop bx
        pop ax
        ret
lcd_put_temp endp

lcd_put_bcd2 proc near
        push ax
        push cx
        mov ah, al
        mov cl, 4
        shr al, cl
        add al, '0'
        call lcd_data
        mov al, ah
        and al, 0fh
        add al, '0'
        call lcd_data
        pop cx
        pop ax
        ret
lcd_put_bcd2 endp

lcd_put_dec2 proc near
        push ax
        push bx
        cmp ax, 99
        jbe pd2_ok
        mov ax, 99
pd2_ok:
        mov bl, 10
        div bl
        add al, '0'
        call lcd_data
        mov al, ah
        add al, '0'
        call lcd_data
        pop bx
        pop ax
        ret
lcd_put_dec2 endp

refresh_lcd proc near
        push ax
        push bx
        push cx
        push dx
        push si

        mov al, ui_mode
        cmp al, prev_ui_md
        je ui_same
        mov prev_ui_md, al
        mov al, 01h
        call lcd_cmd
ui_same:

        cmp ui_mode, ui_live
        jne chk_m_pin
        jmp draw_live
chk_m_pin:
        cmp ui_mode, ui_pin
        je draw_pin
        cmp ui_mode, ui_menu
        je draw_menu
        cmp ui_mode, ui_logs
        je draw_logs
        jmp draw_edit

draw_pin:
        cmp pin_err_cnt, 0
        jne dp_denied

        mov al, 080h
        call lcd_cmd
        mov si, offset str_pin_hdr
        call lcd_puts
        mov al, 0c0h
        call lcd_cmd
        mov cl, 4
        xor bl, bl
dp_lp:
        cmp bl, pin_len
        jae dp_blank
        mov al, '*'
        jmp dp_out
dp_blank:
        mov al, '_'
dp_out:
        call lcd_data
        inc bl
        dec cl
        jnz dp_lp
        mov cx, 16
        call lcd_spaces
        jmp dp_clr34

dp_denied:
        mov al, 080h
        call lcd_cmd
        mov si, offset str_pin_bad
        call lcd_puts
        mov al, 0c0h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts

dp_clr34:
        mov al, 094h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts
        mov al, 0d4h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts
        jmp lcd_done

draw_menu:
        mov al, 080h
        call lcd_cmd
        mov si, offset str_menu1
        call lcd_puts
        mov al, 0c0h
        call lcd_cmd
        mov si, offset str_menu2
        call lcd_puts
        mov al, 094h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts
        mov al, 0d4h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts
        jmp lcd_done

draw_logs:
        mov al, 080h
        call lcd_cmd
        cmp log_count, 0
        jne dl_has
        mov si, offset str_nologs
        call lcd_puts
        mov al, 0c0h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts
        jmp dl_footer
dl_has:
        mov al, log_view_ix
        cmp al, log_count
        jb dl_ix_ok
        xor al, al
        mov log_view_ix, al
dl_ix_ok:
        cmp log_count, max_logs
        jb dl_slot_ok
        add al, log_head
        cmp al, max_logs
        jb dl_slot_ok
        sub al, max_logs
dl_slot_ok:
        mov cl, 3
        shl al, cl
        add al, nvram_log
        mov dl, al
        xor bx, bx
dl_rd:
        mov al, dl
        add al, bl
        call rtc_read_reg
        mov log_rec[bx], al
        inc bx
        cmp bx, 8
        jb dl_rd

        mov al, 'L'
        call lcd_data
        mov al, log_view_ix
        inc al
        xor ah, ah
        call lcd_put_dec2
        mov al, ' '
        call lcd_data
        mov al, 'U'
        call lcd_data
        mov al, log_rec[0]
        and al, 0fh
        add al, '0'
        call lcd_data
        mov al, ' '
        call lcd_data
        mov al, log_rec[1]
        call lcd_put_temp
        mov al, ' '
        call lcd_data
        mov al, log_rec[2]
        call lcd_put_bcd2
        mov al, ':'
        call lcd_data
        mov al, log_rec[3]
        call lcd_put_bcd2
        mov al, ':'
        call lcd_data
        mov al, log_rec[4]
        call lcd_put_bcd2

        mov al, 0c0h
        call lcd_cmd
        mov al, log_rec[5]
        call lcd_put_bcd2
        mov al, '/'
        call lcd_data
        mov al, log_rec[6]
        call lcd_put_bcd2
        mov cx, 2
        call lcd_spaces

        mov si, offset tag_dash
        test log_rec[0], 10h
        jz dl_put_tmp
        mov si, offset tag_tmp
dl_put_tmp:
        call lcd_puts
        mov al, ' '
        call lcd_data

        mov si, offset tag_dash
        test log_rec[0], 20h
        jz dl_put_dor
        mov si, offset tag_dor
dl_put_dor:
        call lcd_puts
        mov cx, 6
        call lcd_spaces

dl_footer:
        mov al, 094h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts
        mov al, 0d4h
        call lcd_cmd
        mov si, offset str_log_ft
        call lcd_puts
        jmp lcd_done

draw_edit:
        mov al, 080h
        call lcd_cmd
        xor bh, bh
        mov bl, edit_unit
        mov al, 'U'
        call lcd_data
        mov al, bl
        add al, '1'
        call lcd_data
        mov si, offset tag_lo
        call lcd_puts
        mov al, edit_lo_tmp
        call lcd_put_temp
        mov si, offset tag_hi
        call lcd_puts
        mov al, edit_hi_tmp
        call lcd_put_temp
        mov cx, 2
        call lcd_spaces

        mov al, 0c0h
        call lcd_cmd
        mov si, offset str_edit_h
        call lcd_puts
        mov al, 094h
        call lcd_cmd
        mov si, offset str_edit_f
        call lcd_puts
        mov al, 0d4h
        call lcd_cmd
        mov si, offset str_blank20
        call lcd_puts
        jmp lcd_done

draw_live:
        xor bx, bx
dlv_lp:
        mov al, line_addrs[bx]
        call lcd_cmd

        mov al, 'U'
        call lcd_data
        mov al, bl
        add al, '1'
        call lcd_data
        mov al, ':'
        call lcd_data

        mov al, tcurr[bx]
        call lcd_put_temp
        mov al, ' '
        call lcd_data

        mov si, offset tag_alm
        cmp alarm_act[bx], 0
        jne dlv_put_stat
        mov si, offset tag_dor
        cmp door_open[bx], 0
        jne dlv_put_stat
        mov si, offset tag_exc
        cmp excur_flag[bx], 0
        jne dlv_put_stat
        mov si, offset tag_ok
dlv_put_stat:
        call lcd_puts

        mov cl, bl
        mov al, relay_mask
        shr al, cl
        mov si, offset tag_roff
        test al, 01h
        jz dlv_put_rly
        mov si, offset tag_ron
dlv_put_rly:
        call lcd_puts

        mov cx, 3
        call lcd_spaces

        inc bx
        cmp bx, 3
        jb dlv_lp

        mov al, 0d4h
        call lcd_cmd
        cmp stat_page, 0
        jne dlv_stat

        mov al, rtc_hr
        call lcd_put_bcd2
        mov al, ':'
        call lcd_data
        mov al, rtc_min
        call lcd_put_bcd2
        mov al, ':'
        call lcd_data
        mov al, rtc_sec
        call lcd_put_bcd2
        mov si, offset str_live_ft
        call lcd_puts
        jmp lcd_done

dlv_stat:
        mov bl, stat_page
        dec bl
        xor bh, bh

        mov al, 'U'
        call lcd_data
        mov al, bl
        add al, '1'
        call lcd_data
        mov al, ':'
        call lcd_data

        cmp adc_valid[bx], 0
        je dlv_no_samp
        mov al, tmin[bx]
        call lcd_put_temp
        mov al, '/'
        call lcd_data
        mov al, tmax[bx]
        call lcd_put_temp
        jmp dlv_stat_tm
dlv_no_samp:
        mov si, offset str_nosamp
        call lcd_puts

dlv_stat_tm:
        mov al, ' '
        call lcd_data

        mov si, bx
        shl si, 1
        mov ax, out_secs[si]
        xor dx, dx
        mov cx, 60
        div cx
        call lcd_put_dec2
        mov al, ':'
        call lcd_data
        mov ax, dx
        call lcd_put_dec2
        mov cx, 2
        call lcd_spaces

lcd_done:
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret
refresh_lcd endp

code    ends

stack   segment stack 'stack'
        dw 512 dup(?)
stack   ends

        end start
