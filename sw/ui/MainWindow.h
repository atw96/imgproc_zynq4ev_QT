#ifndef MAINWINDOW_H
#define MAINWINDOW_H

#include <QWidget>
#include <QLabel>
#include <QVector>
#include <QTimer>

class MainWindow : public QWidget {
	Q_OBJECT
public:
	explicit MainWindow(QWidget *parent = 0);
	void handleKey(const QString &key);
	void gotoPage(const QString &page);
	QString stateJson() const;
	QString pageName() const { return m_pages[m_page]; }

protected:
	void keyPressEvent(QKeyEvent *e);

private:
	void rebuild();
	void applyFocus();
	QLabel *makeRow(const QString &text);

	QWidget *m_status;
	QWidget *m_nav;
	QWidget *m_side;
	QWidget *m_hint;
	QLabel *m_statusText;
	QVector<QLabel *> m_navItems;
	QVector<QLabel *> m_sideItems;
	QStringList m_pages;
	int m_page;
	int m_focusNav;
	int m_sideIndex;
	bool m_inSide;
	bool m_menuVisible;
	QTimer m_idle;
};

#endif
