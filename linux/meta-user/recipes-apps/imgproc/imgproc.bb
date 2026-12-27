SUMMARY = "imgproc Qt stack"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"
SRC_URI = "file://imgprocd \
           file://imgproc-ui \
           file://imgproc-detect \
           file://theme.qss \
           file://imgproc-start.sh \
          "
S = "${WORKDIR}"
inherit update-rc.d
INITSCRIPT_NAME = "imgproc-start.sh"
INITSCRIPT_PARAMS = "start 99 5 2 . stop 20 0 1 6 ."

do_install() {
    install -d ${D}/opt/imgproc/current
    install -d ${D}/etc/init.d
    install -d ${D}/data/captures
    install -m 0755 ${S}/imgprocd ${D}/opt/imgproc/current/imgprocd
    install -m 0755 ${S}/imgproc-ui ${D}/opt/imgproc/current/imgproc-ui
    install -m 0755 ${S}/imgproc-detect ${D}/opt/imgproc/current/imgproc-detect
    install -m 0644 ${S}/theme.qss ${D}/opt/imgproc/current/theme.qss
    install -m 0755 ${S}/imgproc-start.sh ${D}/etc/init.d/imgproc-start.sh
}
FILES_${PN} += "/opt/imgproc /data /etc/init.d/imgproc-start.sh"
