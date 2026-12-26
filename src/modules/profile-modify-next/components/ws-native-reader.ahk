/**
 * 
 * @param {Svaner} App 
 */
WsNativeReader(App) {
    comp := Component(App, A_ThisFunc)

    rsh := ReaderServiceHandler()

    connStatus := signal("未连接")
    connStatusFontStyles := Map(
        "已断开连接", "bold cRed",
        "无服务在线", "bold cRed",
        "● 已连接", "bold cGreen",
        "连接中...", "norm cBlack",
        "default", "norm cBlack"
    )

    effect(rsh.isConnected, notifyConn)
    notifyConn(curState) {
        if (curState == "connected") {
            connStatus.set("● 已连接")
        }
        else if (curState == "connecting") {
            connStatus.set("连接中...")
        }
        else {
            connStatus.set("无服务在线")
        }
    }

    curConnectedService := computed([rsh.port, rsh.isConnected], handleShowCurrentService)
    handleShowCurrentService(curPort, curState) {
        if (curState == "disconnected") {
            return ""
        }

        return "<" rsh.maker.value ":" rsh.port.value ">"
    }

    handleEnableWsReader(ctrl, _) {
        if (ctrl.Value == false) {
            if (rsh.ws) {
                rsh.ws.wsClose()
            }

            connStatus.set("已断开连接")
        }
    }

    handleReconnect(ctrl, _) {
        App["read-btn"].Enabled := false
        App["scan-btn"].Enabled := false

        connStatus.set("连接中...")
        rsh.findService()

        App["read-btn"].Enabled := true
        App["scan-btn"].Enabled := true
    }

    handleSendCommand(ctrl, _) {
        App["read-btn"].Enabled := false
        App["scan-btn"].Enabled := false

        if (rsh.isConnected.value == "disconnected") {
            MsgBox("服务未连接", POPUP_TITLE, "4096 T1 iconx")
            App["read-btn"].Enabled := true
            App["scan-btn"].Enabled := true
            return
        }

        if (rsh.port.value == "8010") {
            rsh.ws.sendText(JSON.stringify({ command: "saveWhite" }))
        }

        rsh.ws.sendText(JSON.stringify({ command: ctrl.Name.replace("-btn") }))

        App["read-btn"].Enabled := true
        App["scan-btn"].Enabled := true
    }

    stopDetectClipChange(*) => OnClipboardChange(detectClipChange, 0)
    handleSnapOcr(ctrl, _) {
        Hotkey("Esc", stopDetectClipChange, "On")
        App.Hide()
        
        OnClipboardChange(detectClipChange)
        Run("ms-screenclip://")
    }
    detectClipChange(dataType) {
        if (dataType != 2) {
            return
        }

        tempSnap := A_Temp "\clipflow-from-ocr.png"
        GdiImage.SaveFromClipboard(tempSnap)

        loop {
            if (FileExist(tempSnap)) {
                break
            }
        }
        
        SetTimer(() => ProfileModifyNext.showOcrResult(,,[tempSnap]), -1)
        Hotkey("Escape", stopDetectClipChange, "Off")
        OnClipboardChange(detectClipChange, 0)
    }


    defineXpos() {
        App["pmn-app-gb"].GetPos(&x,,&w)
        return "x" x + w - 320
    }

    comp.render := this => this.Add(
        StackBox(
            App,
            {
                groupbox: {
                    options: "vws-native-reader-gb Section " defineXpos() " @align[y]:module-selector w320 h50"
                },
                checkbox: {
                    title: "WS Reader",
                    options: "xs10 yp",
                    events: {
                        click: handleEnableWsReader
                    }
                }
            },
            () => [
                App.AddText("xs10 yp+15 w50 h25 h30 0x200", "当前设备"),
                App.AddText("x+5 w70 h30 Center 0x200", "{1}", curConnectedService),
                App.AddText("x+5 w70 h30 Center 0x200", "{1}", connStatus)
                   .SetFontStyles(connStatusFontStyles)
                   .onClick(handleReconnect),
                App.AddButton("vread-btn x+5 yp+1 w25 h25", "读").onClick(handleSendCommand),
                App.AddButton("vscan-btn x+5 w25 h25", "扫").onClick(handleSendCommand),
                App.AddButton("vocr-btn x+5 w35 h25 #ignore-component-behavior", "OCR").onClick(handleSnapOcr)
            ]
        )
    )

    return comp.render()
}