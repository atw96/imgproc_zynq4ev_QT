/* Tiny client for /run/imgprocd.sock used in board verification.
 * Usage: ctl_client "status" "get exp.lines" ... (one query per arg)
 * With no args, reads one command per line from stdin.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

static int one(const char *path, const char *cmd)
{
	int fd = socket(AF_UNIX, SOCK_STREAM, 0);
	struct sockaddr_un addr;
	char buf[4096];
	int n;
	if (fd < 0) {
		perror("socket");
		return 1;
	}
	memset(&addr, 0, sizeof(addr));
	addr.sun_family = AF_UNIX;
	strncpy(addr.sun_path, path, sizeof(addr.sun_path) - 1);
	if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
		perror("connect");
		close(fd);
		return 1;
	}
	{
		char line[1024];
		int len = snprintf(line, sizeof(line), "%s\n", cmd);
		if (len <= 0 || write(fd, line, (size_t)len) != len) {
			perror("write");
			close(fd);
			return 1;
		}
	}
	while ((n = (int)read(fd, buf, sizeof(buf))) > 0) {
		fwrite(buf, 1, (size_t)n, stdout);
		if (memchr(buf, '\n', (size_t)n))
			break;
	}
	close(fd);
	return 0;
}

int main(int argc, char **argv)
{
	const char *path = getenv("IMGPROCD_SOCK");
	int i, rc = 0;
	if (!path)
		path = "/run/imgprocd.sock";
	if (argc > 1) {
		for (i = 1; i < argc; i++)
			if (one(path, argv[i]) != 0)
				rc = 1;
		return rc;
	}
	{
		char line[512];
		while (fgets(line, sizeof(line), stdin)) {
			char *nl = strchr(line, '\n');
			if (nl)
				*nl = 0;
			if (line[0] && one(path, line) != 0)
				rc = 1;
		}
	}
	return rc;
}
