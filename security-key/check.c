// SPDX-License-Identifier: MIT
// Isolated PAM check. Never read a password, PIN or other input from the user.
#define _XOPEN_SOURCE 700
#include <limits.h>
#include <security/pam_appl.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

struct conversation {
    const char *reply;
    bool sent, rejected;
};

static int converse(int count, const struct pam_message **messages,
                    struct pam_response **out, void *data)
{
    struct conversation *state = data;
    int prompt = -1;
    if (count <= 0 || count > PAM_MAX_NUM_MSG || state->rejected)
        return PAM_CONV_ERR;
    for (int i = 0; i < count; ++i) {
        const char *text = messages[i]->msg;
        if (messages[i]->msg_style == PAM_TEXT_INFO) {
            if (text && !strcmp(text, "Press the button on your security key.")) {
                puts("Press the button on your security key.");
                fflush(stdout);
            }
        } else if (messages[i]->msg_style == PAM_PROMPT_ECHO_OFF &&
                   state->reply && !state->sent && prompt < 0 && text &&
                   (!strcmp(text, "Password: ") || !strcmp(text, "Password:"))) {
            prompt = i;
        } else {
            state->rejected = true;
            return PAM_CONV_ERR;
        }
    }
    struct pam_response *responses = calloc(count, sizeof(*responses));
    if (!responses)
        return PAM_BUF_ERR;
    if (prompt >= 0) {
        responses[prompt].resp = strdup(state->reply);
        if (!responses[prompt].resp) {
            free(responses);
            return PAM_BUF_ERR;
        }
        state->sent = true;
    }
    *out = responses;
    return PAM_SUCCESS;
}

int main(int argc, char **argv)
{
    if (geteuid() == 0 || (argc != 4 && argc != 5))
        return 2;
    bool sddm = !strcmp(argv[2], "sddm");
    if ((!sddm && strcmp(argv[2], "kde-u2f")) || !argv[3][0] ||
        (argc == 5 && (!sddm || strcmp(argv[4], "typed"))))
        return 2;

    char directory[PATH_MAX], path[PATH_MAX];
    struct stat st;
    if (!realpath(argv[1], directory) || !strcmp(directory, "/etc/pam.d") ||
        !strcmp(directory, "/usr/lib/pam.d") ||
        snprintf(path, sizeof path, "%s/%s", directory, argv[2]) >= PATH_MAX ||
        lstat(path, &st) || !S_ISREG(st.st_mode) || access(path, R_OK))
        return 2;

    struct conversation state = {.reply = sddm ? (argc == 5 ? "dummy" : "") : NULL};
    const struct pam_conv conv = {converse, &state};
    pam_handle_t *pamh = NULL;
    if (pam_start_confdir(argv[2], argv[3], &conv, directory, &pamh) != PAM_SUCCESS)
        return 2;

    int status = pam_authenticate(pamh, 0);
    int result = 1;
    if (status == PAM_SUCCESS && !state.rejected && state.sent == sddm) {
        status = pam_setcred(pamh, PAM_ESTABLISH_CRED);
        result = status == PAM_SUCCESS && !state.rejected ? 0 : 2;
    } else if (status == PAM_OPEN_ERR || status == PAM_SYMBOL_ERR ||
               status == PAM_SERVICE_ERR || status == PAM_SYSTEM_ERR ||
               status == PAM_BUF_ERR || status == PAM_MODULE_UNKNOWN) {
        result = 2;
    }
    return pam_end(pamh, status) == PAM_SUCCESS ? result : 2;
}
