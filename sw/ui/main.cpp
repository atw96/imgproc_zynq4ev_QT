#include "MainWindow.h"
#include "OsdPresenter.h"

#include <QApplication>
#include <QCommandLineParser>
#include <QTimer>
#include <QDir>
#include <QFile>
#include <QStringList>

#ifndef _WIN32
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#endif

static QString daemonCmd(const char *cmd)
{
#ifdef _WIN32
	(void)cmd;
	return QString();
#else
	int fd = socket(AF_UNIX, SOCK_STREAM, 0);
	struct sockaddr_un addr;
	char buf[256];
	int n;
	QString out;
	if (fd < 0)
		return out;
	memset(&addr, 0, sizeof(addr));
	addr.sun_family = AF_UNIX;
	strncpy(addr.sun_path, "/run/imgprocd.sock", sizeof(addr.sun_path) - 1);
	if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
		close(fd);
		return out;
	}
	{
		char line[160];
		int len = snprintf(line, sizeof(line), "%s\n", cmd);
		if (len > 0)
			(void)write(fd, line, (size_t)len);
	}
	n = (int)read(fd, buf, sizeof(buf) - 1);
	close(fd);
	if (n > 0) {
		buf[n] = 0;
		out = QString::fromUtf8(buf).trimmed();
	}
	return out;
#endif
}

int main(int argc, char **argv)
{
	qputenv("QT_QPA_PLATFORM", qgetenv("QT_QPA_PLATFORM").isEmpty()
					   ? QByteArray("offscreen")
					   : qgetenv("QT_QPA_PLATFORM"));
	QApplication app(argc, argv);
	QCommandLineParser parser;
	parser.addOption({"pc-shot", "Write PNG screenshots", "dir", "reports/P4"});
	parser.addOption({"fb", "Framebuffer device", "dev", "/dev/fb0"});
	parser.process(app);

	QFile qss(QCoreApplication::applicationDirPath() + "/theme.qss");
	if (!qss.exists())
		qss.setFileName("sw/ui/theme.qss");
	if (qss.open(QIODevice::ReadOnly))
		app.setStyleSheet(QString::fromUtf8(qss.readAll()));

	MainWindow w;
	w.show();
	OsdPresenter presenter(&w);
	presenter.openFb(parser.value("fb"));
	presenter.markDirty(QRect(0, 0, 1920, 1080));
	presenter.renderNow();

	if (parser.isSet("pc-shot")) {
		QDir().mkpath(parser.value("pc-shot"));
		QStringList keys;
		keys << "menu" << "down" << "down" << "right";
		presenter.savePng(parser.value("pc-shot") + "/preview.png");
		w.handleKey("menu");
		for (int i = 0; i < 6; i++) {
			presenter.markDirty(QRect(0, 0, 1920, 1080));
			presenter.renderNow();
			presenter.savePng(parser.value("pc-shot") + "/" + w.pageName() + ".png");
			w.handleKey("down");
		}
		return 0;
	}

	QTimer t;
	QObject::connect(&t, &QTimer::timeout, [&]() {
		QString ev = daemonCmd("ui poll");
		if (ev.startsWith("OK key "))
			w.handleKey(ev.mid(7).trimmed());
		else if (ev.startsWith("OK goto "))
			w.gotoPage(ev.mid(8).trimmed());
		presenter.markDirty(QRect(0, 0, 1920, 1080));
		presenter.renderNow();
		daemonCmd(QString("ui focus %1").arg(w.pageName()).toUtf8().constData());
	});
	t.start(33);
	return app.exec();
}
