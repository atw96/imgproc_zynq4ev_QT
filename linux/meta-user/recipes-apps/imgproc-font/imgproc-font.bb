SUMMARY = "WenQuanYi Zen Hei font"
LICENSE = "GPLv2"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-2.0;md5=801f80980d171dd6425610833a22dbe6"
SRC_URI = "file://wqy-zenhei.ttc"
S = "${WORKDIR}"
do_install() {
    install -d ${D}/usr/share/fonts/truetype/wqy
    install -m 0644 ${S}/wqy-zenhei.ttc ${D}/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc
}
FILES_${PN} = "/usr/share/fonts"
