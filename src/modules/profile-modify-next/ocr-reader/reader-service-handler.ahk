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
        this.ws := ""
        this.currentMessage := signal("", { forceUpdate: true })
    }

    connect(port) {
        return WebSocket(
            "ws://127.0.0.1:" port, 
            {
                Message: (self, data) => this.currentMessage.set(data),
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

        this.port.set(0)
    }
}