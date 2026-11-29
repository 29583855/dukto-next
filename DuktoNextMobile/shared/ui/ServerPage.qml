import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

Rectangle {
    id: page

    property var panel
    property color accent: "#268600"

    property string editingAlias: ""

    signal closeRequested()

    Connections {
        target: page.panel

        // 日期：2026-11-29；只在所选资料已成功删除时退出编辑；取消和服务器错误仍保留当前表单。
        function onChanged() {
            var result = page.panel.outcome;
            if (page.editingAlias && result.event === "profile-deleted" && result.profile === page.editingAlias) {
                page.editingAlias = "";
                editTarget.clear();
                editPeerName.clear();
            }
        }
    }

    // 日期：2026-11-26；IPv6回填使用方括号，别名仅代表本机资料，不替换服务端共享名。
    function profileTarget(item) {
        return (item.host.indexOf(":") >= 0 ? "[" + item.host + "]" : item.host) + ":" + item.port;
    }

    // 日期：2026-11-26；选择公开摘要后独立编辑目标，实际认证始终重新读取私有资料。
    function selectProfile(item) {
        profile.text = item.profile;
        editingAlias = item.profile;
        editTarget.text = profileTarget(item);
        editPeerName.text = item.peerName;
        target.text = editTarget.text;
        fingerprint.text = item.fingerprint;
    }

    Dialog {
        id: deleteProfileDialog
        objectName: "serverDeleteProfileDialog"
        property string selectedAlias: ""
        title: "删除本机连接资料"
        modal: true
        width: Math.min(page.width - 24, 480)
        height: Math.min(page.height - 24, 330)
        x: (page.width - width) / 2
        y: Math.max(12, (page.height - height) / 2)
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: ScrollView {
            clip: true
            Label {
                width: deleteProfileDialog.availableWidth
                text: "资料：" + deleteProfileDialog.selectedAlias + "\n删除后本机需要重新配对才能连接。远端授权仍保留，请到服务端另行撤销；其他资料、任务和暂存文件保留。"
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
            }
        }
        onAccepted: {
            if (!panel.busy && !panel.controlBusy && !controller.busy && !mobileFiles.busy)
                panel.execute("profile-delete", {"profile": selectedAlias});
        }
    }

    Dialog {
        id: discardDialog
        objectName: "discardUploadDialog"
        property string selectedRequest: ""
        title: "放弃本地续传"
        modal: true
        width: Math.min(page.width - 24, 480)
        x: (page.width - width) / 2
        y: Math.max(12, (page.height - height) / 2)
        height: Math.min(page.height - 24, 300)
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: ScrollView {
            clip: true
            Label {
                width: discardDialog.availableWidth
                text: "请求：" + discardDialog.selectedRequest + "\n确认释放此请求的本地快照引用？之后可能无法继续原上传。远端任务不会自动取消；请先在任务页取消并查询。实际文件须再点击清理旧暂存。"
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
            }
        }
        onAccepted: {
            if (!panel.busy && !panel.controlBusy && !controller.busy && !mobileFiles.busy)
                mobileFiles.discardUpload(selectedRequest)
        }
    }

    // 日期：2026-11-05；区分磁盘与运行证书并显示核对错误，文案可在窄窗口自动换行。
    function certificateText() {
        const identity = panel.identity;
        if (!identity.certificateStatus)
            return "读取身份后查看证书期限";

        const status = identity.certificateStatus === "expired" ? "已过期" : identity.certificateStatus === "not-yet-valid" ? "尚未生效" : identity.expiringSoon ? "30天内到期" : "有效";
        let message = "证书：" + status + " · 到期 " + identity.expiresUtc;
        if (identity.restartRequired)
            message += "\n磁盘证书已更新，请重新启动所有使用此状态目录的服务。";

        if (identity.activeCertificateError)
            message += "\n无法核对运行身份：" + identity.activeCertificateError;

        return message;
    }

    // 日期：2026-11-05；公开状态映射为中文，原协议值保持用于控制与恢复。
    function stateText(state) {
        const names = {
            "scanning": "扫描中",
            "queued": "排队等待",
            "retrying": "等待网络重试",
            "transferring": "传输中",
            "pausing": "正在暂停",
            "paused": "已暂停",
            "checking": "检查恢复数据",
            "verifying": "校验中",
            "committing": "保存最终结果",
            "completed": "已完成",
            "cancelling": "正在取消",
            "cancelled": "已取消",
            "failed": "失败",
            "interrupted": "已中断，可继续"
        };
        return names[state] || state || "尚无任务";
    }

    // 日期：2026-11-06；四种冲突策略、并发和重试共用核心；跳过选项明确映射，恢复沿用原任务策略。
    function remoteOptions() {
        return {
            "channels": channelCount.currentText,
            "conflict": conflictPolicy.currentIndex === 1 ? "fail" : (conflictPolicy.currentIndex === 2 ? "overwrite" : (conflictPolicy.currentIndex === 3 ? "skip" : "rename")),
            "retries": retryCount.currentText,
            "deadlineSeconds": deadlineSeconds.text,
            "profile": profile.text,
            "share": share.text,
            "remotePath": remotePath.text,
            "output": output.text,
            "requestId": request.text,
            "taskId": taskId.text,
            "paths": resumePaths.text.length ? resumePaths.text.split("\n") : []
        };
    }

    // 日期：2026-11-05；最近失败与复制历史分别显示，恢复成功后明确标记该失败已解决。
    function failureText(item) {
        if (!item.lastFailure)
            return "";

        const failure = item.lastFailure;
        const phases = {
            "prepare": "准备目标",
            "open": "打开或恢复",
            "write": "接收与校验",
            "finish": "最终提交"
        };
        const causes = {
            "receive": "接收失败",
            "write": "写入失败",
            "read": "读取失败",
            "path": "路径不安全或不可用",
            "commit": "提交或结果校验失败",
            "conflict": "目标名称冲突",
            "storage": "存储不足或不可用"
        };
        return "\n" + (failure.resolved ? "先前失败已恢复" : "本项最近失败") + " · " + phases[failure.phase] + " · " + causes[failure.stage] + "（" + failure.code + "）";
    }

    // 日期：2026-11-06；明确区分复制与保留原目标的跳过；历史检查点不等于此刻重验文件。
    function dispositionText(value) {
        const names = {
            "copied": "已复制并提交",
            "skipped": "已跳过，保留原目标",
            "not-executed": "尚无接收记录",
            "planned": "准备中",
            "receiving": "接收中",
            "committing": "提交中，结果待确认"
        };
        return names[value] || value;
    }

    // 日期：2026-11-05；明细游标只取同资料和同任务的已确认上一页，首屏从0开始。
    function queryItems(nextPage) {
        let options = remoteOptions();
        options.after = nextPage && panel.itemPage.taskId === taskId.text && panel.itemPage.profile === profile.text ? panel.itemPage.after : "0";
        panel.execute("task-items", options);
    }

    // 日期：2026-11-04；本机共享与主体授权使用相同显式复选框，默认不开放。
    function localOptions() {
        return {
            "share": localShare.text,
            "path": localPath.text,
            "browse": allowBrowse.checked,
            "download": allowDownload.checked,
            "upload": allowUpload.checked,
            "client": clientId.text
        };
    }

    // 日期：2026-11-05；将已核对的共享授权转换为用户可读文字，不展示协议字段。
    function permissionSummary(grants) {
        let values = [];
        for (let index = 0; index < grants.length; ++index) {
            let grant = grants[index];
            let rights = [];
            if (grant.browse)
                rights.push("浏览");

            if (grant.download)
                rights.push("下载");

            if (grant.upload)
                rights.push("上传");

            values.push(grant.share + "：" + rights.join("、"));
        }
        return values.join("；");
    }

    // 日期：2026-11-05；权限随当前页及选中身份更新，授权修改后不能继续显示旧权限。
    function selectedClientSummary() {
        for (let index = 0; index < panel.clients.length; ++index) {
            let client = panel.clients[index];
            if (client.client === clientId.text)
                return (client.revoked ? "已撤销 · " : "有效 · ") + "修订 " + client.revision + " · " + permissionSummary(client.grants);

        }
        return "选择本页客户端查看其权限；授权修改使用上方共享和权限选项";
    }

    color: "white"

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        RowLayout {
            Layout.margins: 12

            Button {
                text: "‹ 返回"
                objectName: "serverBackButton"
                onClicked: page.closeRequested()
            }

            Label {
                text: "服务器"
                textFormat: Text.PlainText
                color: accent
                font.pixelSize: 27
                Layout.fillWidth: true
            }

            BusyIndicator {
                running: panel.busy || panel.controlBusy
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
            }

        }

        TabBar {
            id: sections

            objectName: "serverSections"
            Layout.fillWidth: true

            TabButton {
                objectName: "serverConnectionTab"
                text: "连接与文件"
            }

            TabButton {
                objectName: "serverTaskTab"
                text: "任务"
            }

            TabButton {
                objectName: "serverLocalTab"
                text: "本机共享"
            }

        }

        StackLayout {
            currentIndex: sections.currentIndex
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
                objectName: "serverClientFlick"
                clip: true
                contentHeight: clientColumn.height + 24

                ColumnLayout {
                    id: clientColumn

                    x: 16
                    y: 8
                    width: parent.width - 32
                    spacing: 8

                    Label {
                        text: "已保存的服务器资料"
                        textFormat: Text.PlainText
                        color: accent
                    }

                    RowLayout {
                        TextField {
                            id: profile

                            objectName: "serverProfile"
                            text: "default"
                            placeholderText: "资料别名"
                            // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                            Accessible.name: placeholderText
                            Layout.fillWidth: true
                            maximumLength: 64
                        }

                        Button {
                            text: "连接"
                            enabled: !panel.busy
                            onClicked: panel.execute("auth", page.remoteOptions())
                        }

                        Button {
                            objectName: "serverRotateCredential"
                            text: "轮换凭据"
                            enabled: !panel.busy && !panel.controlBusy
                            onClicked: panel.execute("rotate", page.remoteOptions())
                        }

                    }

                    CheckBox {
                        id: showProfiles
                        objectName: "serverProfilesExpand"
                        text: "选择 / 管理已保存资料"
                        onCheckedChanged: {
                            if (checked && !panel.busy)
                                panel.execute("profiles", {});
                        }
                    }

                    GroupBox {
                        visible: showProfiles.checked
                        title: "本机连接资料（每页最多100项）"
                        Layout.fillWidth: true

                        ColumnLayout {
                            width: parent.width
                            spacing: 8

                            RowLayout {
                                Button {
                                    objectName: "serverProfilesRefresh"
                                    text: "刷新首页"
                                    enabled: !panel.busy
                                    onClicked: panel.execute("profiles", {})
                                }
                                Button {
                                    objectName: "serverProfilesNext"
                                    text: "下一页"
                                    enabled: !panel.busy && panel.profilePage.more === true
                                    onClicked: panel.execute("profiles", {"after": panel.profilePage.after})
                                }
                            }

                            Label {
                                text: "点击资料回填别名；别名由本机配对时设置，和服务端共享名分别填写。配对、修改或删除成功后请刷新列表。"
                                textFormat: Text.PlainText
                                wrapMode: Text.WrapAnywhere
                                Layout.fillWidth: true
                            }

                            ListView {
                                id: savedProfiles
                                objectName: "serverProfilesList"
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(240, count * 76)
                                clip: true
                                reuseItems: true
                                model: panel.profilePage.entries || []
                                delegate: ItemDelegate {
                                    width: ListView.view.width
                                    height: 76
                                    text: modelData.profile + (modelData.paired ? " · 已配对" : " · 待配对") + "\n" + page.profileTarget(modelData)
                                    Accessible.name: text
                                    contentItem: Label {
                                        text: parent.text
                                        textFormat: Text.PlainText
                                        wrapMode: Text.WrapAnywhere
                                        elide: Text.ElideRight
                                        maximumLineCount: 3
                                    }
                                    onClicked: page.selectProfile(modelData)
                                }
                            }

                            Label {
                                text: page.editingAlias ? "正在管理：" + page.editingAlias : "请选择一份资料后修改或删除"
                                textFormat: Text.PlainText
                                wrapMode: Text.WrapAnywhere
                                Layout.fillWidth: true
                            }
                            TextField {
                                id: editTarget
                                objectName: "serverProfileTarget"
                                placeholderText: "新服务器 IP:端口"
                                // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                                Accessible.name: placeholderText
                                Layout.fillWidth: true
                                maximumLength: 4096
                                enabled: page.editingAlias.length > 0
                            }
                            TextField {
                                id: editPeerName
                                objectName: "serverProfilePeerName"
                                placeholderText: "证书中的服务器名（原资料默认值）"
                                // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                                Accessible.name: placeholderText
                                Layout.fillWidth: true
                                maximumLength: 253
                                enabled: page.editingAlias.length > 0
                            }
                            Label {
                                text: "保存前会用原指纹、服务ID及凭据认证新地址，失败时原资料保留。证书更换请使用下方指纹迁移；轮换待确认时先完成轮换。"
                                textFormat: Text.PlainText
                                wrapMode: Text.WrapAnywhere
                                Layout.fillWidth: true
                            }
                            Button {
                                objectName: "serverProfileSave"
                                text: "验证新地址并保存"
                                Layout.fillWidth: true
                                enabled: page.editingAlias.length > 0 && !panel.busy && !panel.controlBusy && !controller.busy && !mobileFiles.busy
                                onClicked: panel.execute("profile-update", {
                                    "profile": page.editingAlias,
                                    "target": editTarget.text,
                                    "peerName": editPeerName.text
                                })
                            }
                            Button {
                                objectName: "serverProfileDelete"
                                text: "删除本机资料…"
                                Layout.fillWidth: true
                                enabled: page.editingAlias.length > 0 && !panel.busy && !panel.controlBusy && !controller.busy && !mobileFiles.busy
                                onClicked: {
                                    deleteProfileDialog.selectedAlias = page.editingAlias;
                                    deleteProfileDialog.open();
                                }
                            }
                        }
                    }

                    CheckBox {
                        id: showPairing

                        text: "首次连接：展开配对设置"
                    }

                    GroupBox {
                        title: "首次连接 / 配对"
                        visible: showPairing.checked
                        Layout.fillWidth: true

                        ColumnLayout {
                            anchors.fill: parent

                            TextField {
                                id: target

                                objectName: "serverTarget"
                                placeholderText: "服务器 IP:端口（默认 4646）"
                                // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                                Accessible.name: placeholderText
                                Layout.fillWidth: true
                                maximumLength: 4096
                            }

                            TextField {
                                id: fingerprint

                                objectName: "serverFingerprint"
                                placeholderText: "核对服务器 SHA-256 指纹"
                                // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                                Accessible.name: placeholderText
                                Layout.fillWidth: true
                                maximumLength: 64
                            }

                            RowLayout {
                                TextField {
                                    id: credential

                                    objectName: "serverCredential"
                                    placeholderText: "配对文件路径"
                                    // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                                    Accessible.name: placeholderText
                                    Layout.fillWidth: true
                                    maximumLength: 4096
                                }

                                Button {
                                    text: "选择"
                                    onClicked: {
                                        let path = panel.chooseCredential();
                                        if (path)
                                            credential.text = path;

                                    }
                                }

                            }

                            Button {
                                objectName: "serverPairButton"
                                text: "配对并保存资料"
                                enabled: !panel.busy
                                Layout.fillWidth: true
                                onClicked: panel.execute("pair", {
                                    "profile": profile.text,
                                    "target": target.text,
                                    "fingerprint": fingerprint.text,
                                    "credentialFile": credential.text
                                })
                            }

                        }

                    }

                    CheckBox {
                        id: showCertificateMigration

                        objectName: "serverTrustExpand"
                        text: "服务器证书变更 / 资料指纹迁移"
                    }

                    GroupBox {
                        visible: showCertificateMigration.checked
                        Layout.fillWidth: true
                        title: "核对证书后更新当前资料"

                        ColumnLayout {
                            width: parent.width

                            Label {
                                text: "先从服务器管理员处核对新旧指纹。此操作保留原目标、配对身份和任务，连接验证成功后才保存。"
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }

                            Button {
                                objectName: "serverProfileInfoButton"
                                text: "读取当前资料指纹"
                                enabled: !panel.busy
                                onClicked: panel.execute("profile-info", {
                                    "profile": profile.text
                                })
                            }

                            TextArea {
                                text: panel.outcome.event === "profile-info" && panel.outcome.profile === profile.text ? panel.outcome.fingerprint : ""
                                readOnly: true
                                selectByMouse: true
                                textFormat: TextEdit.PlainText
                                wrapMode: TextEdit.WrapAnywhere
                                Layout.fillWidth: true
                            }

                            TextField {
                                id: previousFingerprint

                                objectName: "serverOldFingerprint"
                                placeholderText: "已核对的旧指纹（64位）"
                                maximumLength: 64
                                Layout.fillWidth: true
                            }

                            TextField {
                                id: replacementFingerprint

                                objectName: "serverNewFingerprint"
                                placeholderText: "已核对的新指纹（64位）"
                                maximumLength: 64
                                Layout.fillWidth: true
                            }

                            CheckBox {
                                id: trustConfirmed

                                objectName: "serverTrustConfirmed"
                                text: "已通过可信渠道核对新旧指纹"
                            }

                            Button {
                                objectName: "serverTrustButton"
                                text: "验证并更新资料指纹"
                                Layout.fillWidth: true
                                enabled: !panel.busy && trustConfirmed.checked && previousFingerprint.text.length === 64 && replacementFingerprint.text.length === 64
                                onClicked: panel.execute("trust", {
                                    "profile": profile.text,
                                    "oldFingerprint": previousFingerprint.text,
                                    "fingerprint": replacementFingerprint.text
                                })
                            }

                        }

                    }

                    TextField {
                        id: share

                        objectName: "serverShare"
                        text: "docs"
                        placeholderText: "授权共享名称"
                        maximumLength: 64
                        Layout.fillWidth: true
                    }

                    TextField {
                        id: remotePath

                        objectName: "serverRemotePath"
                        placeholderText: "共享内相对路径；空表示共享根"
                        // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                        Accessible.name: placeholderText
                        maximumLength: 4096
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Button {
                            text: "浏览"
                            objectName: "serverBrowseButton"
                            enabled: !panel.busy
                            onClicked: panel.execute("list", page.remoteOptions())
                        }

                        Button {
                            text: "下一页"
                            enabled: !panel.busy && panel.cursor.length > 0
                            onClicked: {
                                let values = page.remoteOptions();
                                values.cursor = panel.cursor;
                                panel.execute("list", values);
                            }
                        }

                        Button {
                            text: "上级"
                            enabled: remotePath.text.length > 0
                            onClicked: {
                                let parts = remotePath.text.split("/");
                                parts.pop();
                                remotePath.text = parts.join("/");
                            }
                        }

                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 150
                        clip: true
                        model: panel.listingKind === "listing" ? panel.entries : []

                        delegate: ItemDelegate {
                            width: ListView.view.width
                            text: (modelData.type === "directory" ? "▣ " : "") + modelData.name + (modelData.bytes ? " · " + modelData.bytes + " B" : "")
                            onClicked: {
                                remotePath.text = remotePath.text ? remotePath.text + "/" + modelData.name : modelData.name;
                            }

                            contentItem: Label {
                                text: parent.text
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                verticalAlignment: Text.AlignVCenter
                            }

                        }

                        ScrollBar.vertical: ScrollBar {
                        }

                    }

                    RowLayout {
                        TextField {
                            id: output

                            objectName: "serverOutput"
                            placeholderText: "本地保存目录（须已存在）"
                            // 日期：2026-11-26；Qt iOS不以占位符提供名称，显式标注供读屏与系统UI定位。
                            Accessible.name: placeholderText
                            Layout.fillWidth: true
                            maximumLength: 4096
                        }

                        Button {
                            text: "选择"
                            onClicked: {
                                let path = panel.chooseDirectory();
                                if (path)
                                    output.text = path;

                            }
                        }

                    }

                    TextField {
                        id: request

                        objectName: "serverRequest"
                        placeholderText: "可选：原请求 UUID，用于相同内容重试"
                        Layout.fillWidth: true
                        maximumLength: 36
                    }

                    RowLayout {
                        Label {
                            text: "传输并发"
                            textFormat: Text.PlainText
                        }

                        ComboBox {
                            id: channelCount

                            objectName: "serverChannelCount"
                            model: ["1", "2", "4", "8", "16"]
                            enabled: !panel.busy
                            Layout.fillWidth: true
                        }

                    }

                    CheckBox {
                        id: showTransferPolicy

                        objectName: "serverShowTransferPolicy"
                        text: "展开冲突、重试和总时限"
                    }

                    GroupBox {
                        visible: showTransferPolicy.checked
                        title: "传输选项"
                        Layout.fillWidth: true

                        ColumnLayout {
                            anchors.fill: parent

                            Label {
                                text: "同名文件或目录"
                                textFormat: Text.PlainText
                            }

                            ComboBox {
                                id: conflictPolicy

                                objectName: "serverConflictPolicy"
                                model: ["保留双方（自动重命名）", "遇到冲突停止", "覆盖同名普通文件", "跳过同名文件或目录"]
                                enabled: !panel.busy
                                Layout.fillWidth: true
                            }

                            Label {
                                text: conflictPolicy.currentIndex === 3 ? "保留已有同名目标；目录重名时跳过整棵子树，不合并。类型冲突或不安全路径仍报错。恢复沿用原策略，双方均须支持。" : (conflictPolicy.currentIndex === 2 ? "完整校验后替换同名普通文件；目录合并并保留无关文件。恢复沿用原策略。" : "恢复始终沿用原任务策略；先前已完成的文件会保留。")
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }

                            RowLayout {
                                Label {
                                    text: "网络重试次数"
                                    textFormat: Text.PlainText
                                }

                                ComboBox {
                                    id: retryCount

                                    objectName: "serverRetryCount"
                                    model: ["0", "1", "2", "3"]
                                    enabled: !panel.busy
                                    Layout.fillWidth: true
                                }

                            }

                            Label {
                                text: "总时限（秒）"
                                textFormat: Text.PlainText
                            }

                            TextField {
                                id: deadlineSeconds

                                objectName: "serverDeadlineSeconds"
                                text: "86400"
                                placeholderText: "总时限（秒，1..604800）"
                                enabled: !panel.busy
                                maximumLength: 6
                                Layout.fillWidth: true
                            }

                            Label {
                                text: "默认手动恢复。总时限包含扫描、排队、传输和校验；中断后保留检查点。"
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                                color: "#777"
                            }

                        }

                    }

                    RowLayout {
                        Button {
                            text: "上传文件"
                            enabled: !panel.busy
                            onClicked: panel.chooseUpload(page.remoteOptions(), false)
                        }

                        Button {
                            text: "上传目录"
                            enabled: !panel.busy
                            onClicked: panel.chooseUpload(page.remoteOptions(), true)
                        }

                        Button {
                            text: "下载"
                            objectName: "serverDownloadButton"
                            enabled: !panel.busy && output.text.length > 0
                            onClicked: panel.execute("download", page.remoteOptions())
                        }

                    }

                    Button {
                        objectName: "serverSharedUploadButton"
                        Layout.fillWidth: true
                        visible: Number(mobileFiles.incoming.files || 0) > 0
                        text: "上传系统分享文件（" + (mobileFiles.incoming.files || 0) + "项）"
                        enabled: !panel.busy && !panel.controlBusy && !controller.busy && !mobileFiles.busy
                        onClicked: panel.chooseSharedUpload(page.remoteOptions())
                    }

                    Label {
                        text: "上传目标为当前相对目录；下载当前路径。同名处理遵循所选策略。"
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        color: "#777"
                    }

                }

                ScrollBar.vertical: ScrollBar {
                }

            }

            Flickable {
                objectName: "serverTaskFlick"
                clip: true
                contentHeight: taskColumn.height + 24

                ColumnLayout {
                    id: taskColumn

                    x: 16
                    y: 8
                    width: parent.width - 32
                    spacing: 12

                    Label {
                        text: "查询与恢复"
                        color: accent
                        textFormat: Text.PlainText
                        font.pixelSize: 22
                    }

                    RowLayout {
                        Button {
                            objectName: "serverRecoverTasksButton"
                            text: "找回已有任务"
                            enabled: !panel.controlBusy
                            onClicked: panel.execute("tasks", {
                                "profile": profile.text,
                                "after": "0"
                            })
                        }

                        Button {
                            text: "下一页任务"
                            enabled: !panel.controlBusy && panel.tasksMore
                            onClicked: panel.execute("tasks", {
                                "profile": profile.text,
                                "after": panel.tasksAfter
                            })
                        }

                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 130
                        clip: true
                        model: panel.tasks

                        delegate: ItemDelegate {
                            width: ListView.view.width
                            height: 58
                            onClicked: taskId.text = modelData.taskId

                            contentItem: Label {
                                text: modelData.direction + " · " + modelData.share + " · " + page.stateText(modelData.state) + "\n" + modelData.taskId
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                verticalAlignment: Text.AlignVCenter
                            }

                        }

                        ScrollBar.vertical: ScrollBar {
                        }

                    }

                    TextField {
                        id: taskId

                        objectName: "serverTaskId"
                        text: panel.task.taskId || ""
                        placeholderText: "任务 UUID"
                        maximumLength: 36
                        Layout.fillWidth: true
                    }

                    Label {
                        text: "服务器资料：" + profile.text
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        text: "状态：" + page.stateText(panel.task.state) + "\n请求：" + (panel.task.desired || "无") + "\n活动执行者：" + (panel.task.executionActive === undefined ? "请查询" : (panel.task.executionActive ? "是" : "否"))
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    Label {
                        objectName: "serverQueueHint"
                        text: "正在等待可用传输名额；可在此暂停或取消。并发数会按当前可用资源调整。"
                        visible: panel.task.state === "queued"
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        color: "#777"
                    }

                    Label {
                        objectName: "serverTaskConflictPolicy"
                        text: "任务冲突策略：" + (panel.task.conflict === "fail" ? "遇到冲突停止" : (panel.task.conflict === "overwrite" ? "覆盖同名普通文件" : (panel.task.conflict === "skip" ? "跳过同名文件或目录" : "保留双方（自动重命名）")))
                        visible: !!panel.task.taskId
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    ProgressBar {
                        objectName: "serverByteProgress"
                        Layout.fillWidth: true
                        from: 0
                        to: 1
                        // 日期：2026-11-05；零字节任务以最终提交确认显示完成，不能用总量为零推断成功。
                        value: panel.task.state === "completed" ? 1 : (Number(panel.task.total || 0) > 0 ? Math.min(1, Math.max(Number(panel.task.receivedBytes || 0), Number(panel.task.bytes || 0)) / Number(panel.task.total)) : 0)
                        indeterminate: panel.busy && panel.task.state !== "completed" && Number(panel.task.total || 0) === 0
                    }

                    // 日期：2026-11-06；已处理包含跳过，实际接收和确认落盘单列，避免虚报复制量。
                    Label {
                        objectName: "serverTransferAccounting"
                        text: "已接收：" + (panel.task.receivedBytes || panel.task.bytes || "0") + " / " + (panel.task.total || "0") + " B\n已校验落盘：" + (panel.task.confirmedBytes || panel.task.bytes || "0") + " B；恢复：" + (panel.task.restoredBytes || "0") + " B" + (panel.task.accountingVersion === 1 ? "\n已处理：" + (panel.task.handledBytes || panel.task.bytes || "0") + " B；复制：" + (panel.task.copiedBytes || "0") + " B；跳过：" + (panel.task.skippedBytes || "0") + " B\n已复制文件/目录：" + (panel.task.copiedFiles || "0") + "/" + (panel.task.copiedDirectories || "0") + "；跳过文件/目录：" + (panel.task.skippedFiles || "0") + "/" + (panel.task.skippedDirectories || "0") + "；跳过前已接收并丢弃：" + (panel.task.discardedBytes || "0") + " B" : "")
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                    }

                    Label {
                        text: panel.task.state === "transferring" && panel.task.bytesPerSecond !== undefined ? (Number(panel.task.bytesPerSecond) / 1.04858e+06).toFixed(2) + " MiB/s · 剩余传输时间：" + (panel.task.etaSeconds === null ? "估算中" : panel.task.etaSeconds + " 秒") + "（之后仍需校验和提交）" : "完成结果以最终校验和提交确认为准"
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        color: "#777"
                    }

                    Label {
                        text: "请求 UUID：" + (panel.task.requestId || "")
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                        color: "#777"
                    }

                    RowLayout {
                        Button {
                            objectName: "serverQueryButton"
                            text: "查询"
                            enabled: !panel.controlBusy
                            onClicked: panel.execute("task", page.remoteOptions())
                        }

                        Button {
                            objectName: "serverPauseButton"
                            text: "暂停"
                            enabled: !panel.controlBusy
                            onClicked: panel.execute("pause", page.remoteOptions())
                        }

                        Button {
                            objectName: "serverCancelButton"
                            text: "取消任务"
                            enabled: !panel.controlBusy
                            onClicked: panel.execute("cancel", page.remoteOptions())
                        }

                    }

                    RowLayout {
                        Button {
                            objectName: "serverItemsFirstButton"
                            text: "逐项明细"
                            enabled: !panel.controlBusy && taskId.text.length === 36
                            onClicked: page.queryItems(false)
                        }

                        Button {
                            objectName: "serverItemsNextButton"
                            text: "下一页"
                            enabled: !panel.controlBusy && panel.itemPage.taskId === taskId.text && panel.itemPage.profile === profile.text && !!panel.itemPage.more
                            onClicked: page.queryItems(true)
                        }

                    }

                    ColumnLayout {
                        visible: panel.itemPage.taskId === taskId.text && panel.itemPage.profile === profile.text
                        Layout.fillWidth: true

                        Label {
                            objectName: "serverItemsSummary"
                            text: panel.itemPage.available ? "接收端持久记录（每页最多100项）。批次状态：" + page.stateText(panel.itemPage.taskState) + "；当前文件如有改动需重新校验。" : "本机尚无可用接收记录或冻结清单。下载明细须在原下载机器查询。"
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        ListView {
                            objectName: "serverItemsList"
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(240, contentHeight)
                            clip: true
                            model: panel.itemPage.entries || []

                            delegate: Label {
                                width: ListView.view.width
                                text: modelData.path + " → " + (modelData.target || "尚无目标") + "\n" + page.dispositionText(modelData.disposition) + " · 检查点 " + modelData.confirmedBytes + " / " + modelData.bytes + " B" + page.failureText(modelData)
                                textFormat: Text.PlainText
                                wrapMode: Text.WrapAnywhere
                                padding: 5
                            }

                            ScrollBar.vertical: ScrollBar {
                            }

                        }

                    }

                    Label {
                        text: "继续上传自动恢复原请求的私有快照；继续下载使用“连接与文件”的原保存目录。"
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        color: "#777"
                    }

                    ScrollView {
                        visible: false
                        Layout.fillWidth: true
                        Layout.preferredHeight: 0

                        TextArea {
                            id: resumePaths

                            placeholderText: "原上传文件/目录（每行一个）"
                            visible: false
                            // 日期：2026-11-25；移动端从请求引用恢复原沙箱路径，禁止重新选择替换。
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.WrapAnywhere
                        }

                    }

                    Button {
                        objectName: "serverResumeButton"
                        text: "继续原任务"
                        enabled: !panel.busy && !panel.controlBusy
                        onClicked: panel.execute("resume", page.remoteOptions())
                    }

                    Button {
                        text: "放弃指定请求的本地续传"
                        enabled: request.text.length === 36 && !panel.busy && !panel.controlBusy && !controller.busy && !mobileFiles.busy
                        onClicked: {
                            discardDialog.selectedRequest = request.text
                            discardDialog.open()
                        }
                    }

                    Button {
                        text: "断开当前连接"
                        enabled: panel.busy
                        onClicked: panel.disconnectTransfer()
                    }

                    Label {
                        text: "请求须查询到已暂停/已取消才算生效。断开保留恢复数据；取消为终态，目前保留临时数据待管理。"
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        color: "#777"
                    }

                }

                ScrollBar.vertical: ScrollBar {
                }

            }

            Flickable {
                objectName: "serverLocalFlick"
                clip: true
                contentHeight: localColumn.height + 24

                ColumnLayout {
                    id: localColumn

                    x: 16
                    y: 8
                    width: parent.width - 32
                    spacing: 8

                    Label {
                        text: "本机作为服务器"
                        textFormat: Text.PlainText
                        color: accent
                        font.pixelSize: 22
                    }

                    TextField {
                        id: names

                        text: "127.0.0.1"
                        placeholderText: "证书对应的本机 IP/主机名，逗号分隔"
                        Layout.fillWidth: true
                        maximumLength: 4096
                    }

                    RowLayout {
                        Button {
                            text: "建立身份"
                            enabled: !panel.busy
                            onClicked: panel.execute("init", {
                                "names": names.text
                            })
                        }

                        Button {
                            text: "读取身份"
                            enabled: !panel.busy
                            onClicked: panel.execute("info", {
                            })
                        }

                    }

                    Label {
                        text: "服务器 UUID：" + (panel.identity.serverId || "尚未建立")
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                    }

                    TextArea {
                        text: panel.identity.fingerprint || ""
                        readOnly: true
                        selectByMouse: true
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.WrapAnywhere
                        Layout.fillWidth: true
                        color: accent
                    }

                    Label {
                        objectName: "serverCertificateStatus"
                        text: page.certificateText()
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        color: (panel.identity.certificateStatus && panel.identity.certificateStatus !== "valid") || panel.identity.expiringSoon || panel.identity.restartRequired ? "#b33a1c" : accent
                        Layout.fillWidth: true
                    }

                    CheckBox {
                        id: showCertificateRenewal

                        objectName: "serverRenewExpand"
                        text: "证书续期"
                    }

                    GroupBox {
                        visible: showCertificateRenewal.checked
                        title: "保留服务器身份并续期"
                        Layout.fillWidth: true

                        ColumnLayout {
                            width: parent.width

                            Label {
                                text: "续期会更换证书和私钥，保留服务器UUID、授权和任务。现有服务继续使用旧证书，重启后采用新证书；随后在各客户端迁移资料指纹。"
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }

                            TextField {
                                id: renewalNames

                                objectName: "serverRenewNames"
                                placeholderText: "新IP/主机名，留空保留原名称"
                                maximumLength: 4096
                                Layout.fillWidth: true
                            }

                            TextField {
                                id: certificateDays

                                objectName: "serverCertificateDays"
                                text: "365"
                                placeholderText: "有效期1..825天"
                                maximumLength: 3
                                Layout.fillWidth: true
                            }

                            CheckBox {
                                id: renewalConfirmed

                                objectName: "serverRenewConfirmed"
                                text: "已核对指纹并了解后续步骤"
                            }

                            Button {
                                objectName: "serverRenewButton"
                                text: "续期并保存新证书"
                                Layout.fillWidth: true
                                enabled: !panel.busy && renewalConfirmed.checked && !!panel.identity.fingerprint
                                onClicked: {
                                    panel.execute("renew", {
                                        "fingerprint": panel.identity.fingerprint,
                                        "names": renewalNames.text,
                                        "certificateDays": certificateDays.text
                                    });
                                    renewalConfirmed.checked = false;
                                }
                            }

                        }

                    }

                    RowLayout {
                        TextField {
                            id: bind

                            text: "0.0.0.0"
                            placeholderText: "监听地址"
                            Layout.fillWidth: true
                            maximumLength: 128
                        }

                        SpinBox {
                            id: port

                            from: 1
                            to: 65535
                            value: 4646
                            editable: true
                        }

                    }

                    Button {
                        text: panel.serving ? "停止本机服务" : "启动本机 TLS 服务"
                        Layout.fillWidth: true
                        onClicked: panel.setServing(!panel.serving, bind.text, port.value)
                    }

                    CheckBox {
                        id: showBudget

                        objectName: "serverBudgetExpand"
                        text: "状态存储预算"
                    }

                    GroupBox {
                        title: "已登记的状态占用"
                        visible: showBudget.checked
                        Layout.fillWidth: true

                        ColumnLayout {
                            anchors.fill: parent

                            Button {
                                objectName: "serverBudgetRead"
                                text: "刷新预算"
                                enabled: !panel.controlBusy
                                onClicked: panel.execute("budget-show", {
                                })
                            }

                            Label {
                                objectName: "serverBudgetSummary"
                                text: panel.budget.domain ? "查询时额度：" + panel.budget.limit + " B\n已登记占用：" + panel.budget.committed + " B\n未决预留：" + panel.budget.reserved + " B\n剩余额度：" + panel.budget.available + " B\n超额：" + panel.budget.deficit + " B" : "刷新可读取已有预算；尚未建立状态时，请先建立身份或连接服务器。"
                                textFormat: Text.PlainText
                                wrapMode: Text.WrapAnywhere
                                Layout.fillWidth: true
                            }

                            Repeater {
                                model: panel.budget.categories || []

                                delegate: Label {
                                    Layout.fillWidth: true
                                    text: ({
                                        "history": "历史",
                                        "metadata": "元数据",
                                        "body": "临时正文",
                                        "unknown": "未知占用"
                                    })[modelData.name] + "：\n额度 " + modelData.limit + " B；占用 " + modelData.committed + " B；预留 " + modelData.reserved + " B\n剩余 " + modelData.available + " B；超额 " + modelData.deficit + " B"
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WrapAnywhere
                                }

                            }

                            Label {
                                objectName: "serverBudgetScope"
                                text: "这里只包括已登记项目及未知文件的保守高水位，不是全部磁盘用量。剩余额度不是磁盘剩余空间。生产写前限制与自动回收尚未启用；可回收量尚未确定。数值为查询时快照。" + (panel.budget.overdrawn ? "\n已登记用量超额，请先停止新任务并使用命令行核对状态；不会自动删除文件。" : "")
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                                color: "#777"
                            }

                        }

                    }

                    CheckBox {
                        id: showSessionPolicy

                        objectName: "serverSessionExpand"
                        text: "认证会话有效期设置"
                    }

                    GroupBox {
                        title: "本机认证会话"
                        visible: showSessionPolicy.checked
                        Layout.fillWidth: true

                        ColumnLayout {
                            anchors.fill: parent

                            SpinBox {
                                id: sessionSeconds

                                objectName: "serverSessionSeconds"
                                from: 1
                                to: 86400
                                value: panel.sessionSeconds
                                editable: true
                                Layout.fillWidth: true
                            }

                            RowLayout {
                                Button {
                                    objectName: "serverSessionRead"
                                    text: "读取"
                                    enabled: !panel.busy
                                    onClicked: panel.execute("session-show", {
                                    })
                                }

                                Button {
                                    objectName: "serverSessionSave"
                                    text: "保存"
                                    enabled: !panel.busy
                                    onClicked: panel.execute("session-set", {
                                        "sessionSeconds": String(sessionSeconds.value)
                                    })
                                }

                            }

                            Label {
                                text: "单位：秒，范围 1–86400，默认 24 小时。更改后新连接生效。到期后使用相同资料重新连接，继续原任务。"
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                                color: "#777"
                            }

                        }

                    }

                    TextField {
                        id: localShare

                        text: "docs"
                        placeholderText: "共享名称"
                        Layout.fillWidth: true
                        maximumLength: 64
                    }

                    RowLayout {
                        TextField {
                            id: localPath

                            placeholderText: "本机共享目录"
                            Layout.fillWidth: true
                            maximumLength: 4096
                        }

                        Button {
                            text: "选择"
                            onClicked: {
                                let path = panel.chooseDirectory();
                                if (path)
                                    localPath.text = path;

                            }
                        }

                    }

                    RowLayout {
                        CheckBox {
                            id: allowBrowse

                            text: "浏览"
                        }

                        CheckBox {
                            id: allowDownload

                            text: "下载"
                        }

                        CheckBox {
                            id: allowUpload

                            text: "上传"
                        }

                    }

                    RowLayout {
                        Button {
                            text: "保存共享"
                            enabled: !panel.busy
                            onClicked: panel.execute("share-add", page.localOptions())
                        }

                        Button {
                            text: "移除"
                            enabled: !panel.busy
                            onClicked: panel.execute("share-remove", page.localOptions())
                        }

                        Button {
                            text: "查看"
                            enabled: !panel.busy
                            onClicked: panel.execute("shares", {
                            })
                        }

                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 100
                        clip: true
                        model: panel.listingKind === "shares" ? panel.entries : []

                        delegate: ItemDelegate {
                            width: ListView.view.width
                            text: modelData.name + " · " + (modelData.root || "")

                            contentItem: Label {
                                text: parent.text
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                verticalAlignment: Text.AlignVCenter
                            }

                        }

                        ScrollBar.vertical: ScrollBar {
                        }

                    }

                    Button {
                        text: "颁发本共享的配对文件"
                        enabled: !panel.busy
                        Layout.fillWidth: true
                        onClicked: panel.execute("pairing", page.localOptions())
                    }

                    Label {
                        text: "已配对客户端（包含已撤销）"
                        textFormat: Text.PlainText
                        color: accent
                    }

                    RowLayout {
                        Button {
                            objectName: "serverClientsRefresh"
                            text: "刷新客户端"
                            enabled: !panel.busy
                            onClicked: panel.execute("clients", {
                            })
                        }

                        Button {
                            objectName: "serverClientsNext"
                            text: "下一页"
                            enabled: !panel.busy && panel.clientsMore
                            onClicked: panel.execute("clients", {
                                "after": panel.clientsAfter
                            })
                        }

                    }

                    ListView {
                        objectName: "serverClientsList"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 150
                        clip: true
                        model: panel.clients

                        delegate: ItemDelegate {
                            objectName: "serverClientEntry"
                            width: ListView.view.width
                            text: (modelData.revoked ? "已撤销 · " : "有效 · ") + modelData.client
                            onClicked: clientId.text = modelData.client

                            contentItem: Label {
                                text: parent.text
                                textFormat: Text.PlainText
                                elide: Text.ElideMiddle
                                verticalAlignment: Text.AlignVCenter
                            }

                        }

                        ScrollBar.vertical: ScrollBar {
                        }

                    }

                    Label {
                        id: clientPermissions

                        objectName: "serverClientPermissions"
                        text: page.selectedClientSummary()
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                        color: "#666"
                    }

                    TextField {
                        id: clientId

                        objectName: "serverClientId"
                        placeholderText: "客户端 UUID（从列表选择或输入）"
                        Layout.fillWidth: true
                        maximumLength: 36
                    }

                    RowLayout {
                        Button {
                            objectName: "serverClientGrant"
                            text: "更新客户端权限"
                            enabled: !panel.busy
                            onClicked: panel.execute("grant", page.localOptions())
                        }

                        Button {
                            objectName: "serverClientRevoke"
                            text: "撤销客户端"
                            enabled: !panel.busy
                            onClicked: panel.execute("revoke", page.localOptions())
                        }

                    }

                    Label {
                        text: "本机状态目录：" + panel.directory
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        Layout.fillWidth: true
                        color: "#888"
                    }

                }

                ScrollBar.vertical: ScrollBar {
                }

            }

        }

        Rectangle {
            height: 1
            Layout.fillWidth: true
            color: accent
            opacity: 0.5
        }

        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: 76
            Layout.margins: 10

            TextArea {
                text: panel.status
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                color: "#555"
            }

        }

    }

}
