#include "MainWindow.h"
#include "theme.h"

#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QKeyEvent>
#include <QFile>
#include <QStyle>

MainWindow::MainWindow(QWidget *parent)
	: QWidget(parent), m_page(0), m_focusNav(0), m_sideIndex(0),
	  m_inSide(false), m_menuVisible(false)
{
	setObjectName("root");
	setFixedSize(1920, 1080);
	setAttribute(Qt::WA_TranslucentBackground, true);
	m_pages << "preview" << "detect" << "image" << "camera" << "gallery" << "settings";

	m_status = new QWidget(this);
	m_status->setObjectName("status");
	m_status->setGeometry(0, 0, 1920, THEME_STATUS_H);
	m_statusText = new QLabel(m_status);
	m_statusText->setGeometry(16, 8, 1880, 48);
	m_statusText->setObjectName("title");

	m_nav = new QWidget(this);
	m_nav->setObjectName("nav");
	m_nav->setGeometry(0, THEME_STATUS_H, THEME_NAV_W, 1080 - THEME_STATUS_H - THEME_HINT_H);

	m_side = new QWidget(this);
	m_side->setObjectName("side");
	m_side->setGeometry(1920 - THEME_SIDE_W, THEME_STATUS_H, THEME_SIDE_W,
			    1080 - THEME_STATUS_H - THEME_HINT_H);

	m_hint = new QWidget(this);
	m_hint->setObjectName("hint");
	m_hint->setGeometry(0, 1080 - THEME_HINT_H, 1920, THEME_HINT_H);
	QLabel *hint = new QLabel(QString::fromUtf8("↑↓ 选择   ←→ 调节   Enter 确认   Esc 返回"), m_hint);
	hint->setGeometry(16, 8, 1800, 32);
	hint->setObjectName("dim");

	QStringList navs;
	navs << QString::fromUtf8("预览") << QString::fromUtf8("识别") << QString::fromUtf8("图像")
	     << QString::fromUtf8("相机") << QString::fromUtf8("图库") << QString::fromUtf8("设置");
	for (int i = 0; i < navs.size(); i++) {
		QLabel *lb = new QLabel(navs[i], m_nav);
		lb->setGeometry(8, 8 + i * THEME_ROW_H, THEME_NAV_W - 16, THEME_ROW_H - 8);
		m_navItems.append(lb);
	}

	QFile qss(":/theme.qss");
	if (!qss.exists()) {
		QFile f2("theme.qss");
		if (f2.open(QIODevice::ReadOnly))
			setStyleSheet(QString::fromUtf8(f2.readAll()));
	}

	connect(&m_idle, &QTimer::timeout, this, [this]() {
		m_menuVisible = false;
		rebuild();
	});
	m_idle.setInterval(30000);
	m_idle.start();
	rebuild();
}

QLabel *MainWindow::makeRow(const QString &text)
{
	QLabel *lb = new QLabel(text, m_side);
	m_sideItems.append(lb);
	return lb;
}

void MainWindow::rebuild()
{
	m_statusText->setText(QString::fromUtf8("AXU4EVB  1920×1080  30fps    识别:%1    %2")
				      .arg(QString::fromUtf8("关"))
				      .arg(m_pages[m_page]));
	bool showMenu = m_menuVisible && m_page != 0;
	m_nav->setVisible(showMenu);
	m_side->setVisible(showMenu);
	m_hint->setVisible(m_menuVisible);

	qDeleteAll(m_sideItems);
	m_sideItems.clear();
	QStringList rows;
	if (m_page == 1) {
		rows << QString::fromUtf8("识别开关    关")
		     << QString::fromUtf8("置信度    0.40")
		     << QString::fromUtf8("NMS    0.45")
		     << QString::fromUtf8("类别筛选    全部");
	} else if (m_page == 2) {
		rows << QString::fromUtf8("白平衡    锁定")
		     << QString::fromUtf8("饱和度    1024")
		     << QString::fromUtf8("降噪    开")
		     << QString::fromUtf8("锐化    1024")
		     << QString::fromUtf8("恢复默认");
	} else if (m_page == 3) {
		rows << QString::fromUtf8("曝光模式    手动")
		     << QString::fromUtf8("曝光行数    1770")
		     << QString::fromUtf8("增益    280")
		     << QString::fromUtf8("AE 目标    112");
	} else if (m_page == 4) {
		rows << QString::fromUtf8("暂无抓拍")
		     << QString::fromUtf8("删除需二次确认");
	} else if (m_page == 5) {
		rows << QString::fromUtf8("语言    中文")
		     << QString::fromUtf8("网络    10.0.0.10")
		     << QString::fromUtf8("菜单隐藏    30 s")
		     << QString::fromUtf8("恢复出厂")
		     << QString::fromUtf8("版本    qt-ui");
	} else {
		rows << QString::fromUtf8("冻结画面")
		     << QString::fromUtf8("抓拍");
	}
	for (int i = 0; i < rows.size(); i++) {
		QLabel *lb = makeRow(rows[i]);
		lb->setGeometry(16, 16 + i * THEME_ROW_H, THEME_SIDE_W - 32, THEME_ROW_H - 8);
		lb->show();
	}
	applyFocus();
}

void MainWindow::applyFocus()
{
	for (int i = 0; i < m_navItems.size(); i++) {
		bool on = (!m_inSide && i == m_page);
		m_navItems[i]->setProperty("focused", on);
		m_navItems[i]->setStyleSheet(on ? "border: 3px solid #FFB000; color: #F2F2F0;"
						: "border: 3px solid transparent; color: #F2F2F0;");
		m_navItems[i]->style()->unpolish(m_navItems[i]);
		m_navItems[i]->style()->polish(m_navItems[i]);
	}
	for (int i = 0; i < m_sideItems.size(); i++) {
		bool on = (m_inSide && i == m_sideIndex);
		m_sideItems[i]->setProperty("focused", on);
		m_sideItems[i]->setStyleSheet(on ? "border: 3px solid #FFB000; color: #F2F2F0;"
						 : "border: 3px solid transparent; color: #F2F2F0;");
		m_sideItems[i]->show();
	}
	update();
}

void MainWindow::handleKey(const QString &key)
{
	m_idle.start();
	if (key == "menu" || key == "ok") {
		m_menuVisible = true;
		if (m_page == 0) {
			m_page = 2;
			m_focusNav = 2;
		}
	} else if (key == "back") {
		if (m_inSide)
			m_inSide = false;
		else {
			m_menuVisible = false;
			m_page = 0;
		}
	} else if (key == "up") {
		if (!m_menuVisible)
			m_menuVisible = true;
		if (m_inSide)
			m_sideIndex = qMax(0, m_sideIndex - 1);
		else
			m_focusNav = qMax(0, m_focusNav - 1);
	} else if (key == "down") {
		if (!m_menuVisible)
			m_menuVisible = true;
		if (m_inSide)
			m_sideIndex = qMin(m_sideItems.size() - 1, m_sideIndex + 1);
		else
			m_focusNav = qMin(m_navItems.size() - 1, m_focusNav + 1);
	} else if (key == "right" || key == "tab") {
		m_menuVisible = true;
		if (!m_inSide) {
			m_page = m_focusNav;
			m_inSide = true;
			m_sideIndex = 0;
		}
	} else if (key == "left") {
		m_inSide = false;
	}
	if (!m_inSide)
		m_page = m_focusNav;
	else
		m_focusNav = m_page;
	rebuild();
}

void MainWindow::keyPressEvent(QKeyEvent *e)
{
	switch (e->key()) {
	case Qt::Key_Up: handleKey("up"); break;
	case Qt::Key_Down: handleKey("down"); break;
	case Qt::Key_Left: handleKey("left"); break;
	case Qt::Key_Right: handleKey("right"); break;
	case Qt::Key_Return:
	case Qt::Key_Enter: handleKey("ok"); break;
	case Qt::Key_Escape: handleKey("back"); break;
	case Qt::Key_Tab: handleKey("tab"); break;
	default: QWidget::keyPressEvent(e); break;
	}
}

void MainWindow::gotoPage(const QString &page)
{
	int i = m_pages.indexOf(page);
	if (i < 0)
		return;
	m_page = i;
	m_focusNav = i;
	m_inSide = false;
	m_menuVisible = (i != 0);
	m_idle.start();
	rebuild();
}

QString MainWindow::stateJson() const
{
	return QString("{\"page\":\"%1\",\"focus\":\"%2\",\"value\":\"\"}")
		.arg(m_pages[m_page])
		.arg(m_inSide ? QString("side/%1").arg(m_sideIndex)
			      : QString("nav/%1").arg(m_focusNav));
}
