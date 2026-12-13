class ReaderServiceHandler {
    static portsWithMakers := OrderedMap(
        "8010", "雄帝",
        "90", "文通",
        "17181", "科蓝",
        "17182", "科蓝",
    )

    __New() {
        ReaderServiceHandler.portsWithMakers.default := ""
        this.port := signal("")
        this.maker := ""

        ; foundWS := this.findService()
        ; if (!foundWS) {
        ;     Msgbox("证件读卡机服务不在线")
        ; }

        this.ws := ""
        this.currentMesssage := ""
    }

    connect(port) {
        return WebSocket(
            "ws://127.0.0.1:" port, 
            {
                Message: (self, data) => this.currentMessage := data,
                Open: (*) => this.onOpenCallback(port),
                Close: (*) => this.onCloseCallback(),
            }, 
        )
    }

    onOpenCallback(port) {
        this.port.set(port)
        this.maker := ReaderServiceHandler.portsWithMakers[port]
        ; TrayTip("已连接至 " port ":" ReaderServiceHandler.portsWithMakers[port])
    }

    onCloseCallback() {
        this.port.set("")
        this.maker := ""
        ; TrayTip("已断开连接")
    }

    findService(definPort := "") {
        if (definPort) {
            return this.connect(definPort)
        }

        for (port, maker in ReaderServiceHandler.portsWithMakers) {
            ws := this.connect(port)
            if (this.port.value) {
                this.ws := ws
                return ws
            }
        }

        return false
    }
}