/**
 * 
 * @param {Svaner} App 
 */
OcrReaderSettings(App) {
    rsh := ReaderServiceHandler()

    connStatus := signal("未连接")
    connStatusFontStyles := Map(
        "已断开连接", "bold cRed",
        "无服务在线", "bold cRed",
        "● 已连接", "bold cGreen",
        "连接中...", "norm cBlack",
        "default", "norm cBlack"
    )

    effect(rsh.port, notifyConn)
    notifyConn(curPort) {
        connStatus.set(!curPort ? "无服务在线" : "● 已连接")
    }

    handleReconnect(ctrl, _) {
        connStatus.set("连接中...")

        if (ctrl is Gui.DDL) {
            rsh.connect(Ctrl.Text.split(":")[2])
        }
        else if (ctrl is Gui.Text) {
            rsh.findService()

            index := ReaderServiceHandler.portsWithMakers.keys().findIndex(p => p == rsh.port.value)
            App["service-selector"].Choose(index)
        }
        ; connStatus.set(!rsh.port.value ? "无服务在线" : "● 已连接")
    }

    handleSendCommand(ctrl, _) {
        if (!rsh.port.value) {
            MsgBox("服务未连接", POPUP_TITLE, "4096 T1 iconx")
            return
        }

        rsh.ws.send(JSON.stringify({ command: ctrl.Name.replace("-btn") }))
    }

    App.defineDirectives(
        "@use:ocr-set-text", "xs10 yp+30 w100 h25",
    )

    render() {
        StackBox(
            App, {
                font: {
                    name: "微软雅黑",
                    options: "s10 bold"
                },
                groupbox: {
                    title: "证件读卡设备设置",
                    options: "Section vreader-setting-gb x30 y40 w320 h120"
                }
            },
            () => [
                App.AddText("@use:ocr-set-text h20 0x200 vport-maker-label", "当前设备型号:端口"),
                App.AddDDL(
                    "vservice-selector x+5 w120 @align[y]:port-maker-label Choose1",
                    ReaderServiceHandler.portsWithMakers.entries().map(e => e[2] ":" e[1]),
                ).onChange(handleReconnect),
                App.AddText("x+5 w75 h20 0x200 Center", "{1}", connStatus)
                .SetFontStyles(connStatusFontStyles)
                .onClick(handleReconnect),
                StackBox(
                    App, {
                        font: {
                            name: "微软雅黑",
                            options: "s10 bold"
                        },
                        groupbox: {
                            options: "Section xs10 yp+20 w300 h60"
                        }
                    },
                    () => [
                        App.AddButton("vread-btn xs10 yp+20 w130 h30", "读 取 证 件").onClick(handleSendCommand),
                        App.AddButton("vscan-btn x+20 w130 h30", "扫 描 证 件").onClick(handleSendCommand),
                        ; App.AddButton("x+5 w80 h100", "扫描证件"),
                    ]
                )
            ]
        )


    }

    return render()
}