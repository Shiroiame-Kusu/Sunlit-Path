// SPDX-License-Identifier: MIT
// SDDM 0.21 supplies one response. Only an empty response from the configured
// account selects the key branch. PAM owns the token throughout.
#include <security/pam_ext.h>
#include <security/pam_modules.h>
#include <string.h>

PAM_EXTERN int pam_sm_authenticate(pam_handle_t *pamh, int flags,
                                   int argc, const char **argv)
{
    (void)flags;
    const void *service = NULL, *user = NULL;
    const char *token = NULL;

    if (!pamh || argc != 1 || !argv || !argv[0] || !argv[0][0] ||
        pam_get_item(pamh, PAM_SERVICE, &service) != PAM_SUCCESS ||
        !service || strcmp(service, "sddm") != 0 ||
        pam_get_item(pamh, PAM_USER, &user) != PAM_SUCCESS ||
        !user || strcmp(user, argv[0]) != 0 ||
        pam_get_authtok(pamh, PAM_AUTHTOK, &token, NULL) != PAM_SUCCESS ||
        !token || token[0] != '\0')
        return PAM_AUTH_ERR;

    // The next rules must require pam_u2f. This module never authenticates.
    return PAM_IGNORE;
}

PAM_EXTERN int pam_sm_setcred(pam_handle_t *pamh, int flags,
                              int argc, const char **argv)
{
    (void)pamh;
    (void)flags;
    (void)argc;
    (void)argv;
    return PAM_SUCCESS;
}
