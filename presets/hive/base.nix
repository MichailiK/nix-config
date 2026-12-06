{
  lib,
  config,
  ...
}: {
  imports = [../base.nix];
  mich.hive.defaultUser = let
    hashedPasswordPath = config.mich.hive.secrets.paths."hive-user-default-password" or null;
  in {
    name = "michaili";
    description = "Michail K";
    authorizedKeys = [
      # YubiKey 5C NFC (0006:25423242)
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDBPdXDjM1HCFeyUArCtdR+oE5kqu2IQqUQI4BcT9HNCHc5W6O7tIQ10uLbskjpGJ0i3L4DStJ4AJCiJLCM9utihkrcDXCsPh7FXRhqMZkEGB5UjDCc7Av+KoJUOLrsG+hugUtKhJlQ2S6t1XjqikvN/6o8qwNJ3po1aF0UMUOok1MjMrBrVP7XKKMS5NBk9XkCxZB0VoQ9CR9TiedsVAcgxKWaMJzQ7iYdROkH2nRQ6tI/x1knwD44XREFSkODaBHs9q0OXTe/80nUVWjRjeez9RvKPXFv/XXhHmBfsDBYhRK7NALd5WagpyQOfBpR+9jthERb3KLDzx1ScHxGIgb6dUcdjuPUEwN5/ZPrb0GouMFj9o7Biuo3LC/bC5SiouR68mNRajYLcEHuDRSn2EFRkCr5FlsvBGaOlh2CbrDx/exDJ6GUVfSK1uaUZCvJTTQIinXikoZZoTcv0t3gbPLYOhAqqYCt7HXe1gwsMLadJTmldCffYDpZP0Y9SXOuPEz3NlTk3CRKuahbcC+30eaGpIfkuYG9rQRd4P3cFXDNgycXR6FuR5zt7WYosgEgbLLta37uNUrugckWZ3RfwFf04CJaOj2aW5krFH40GVuzsNROJ7pfGVDI/7ceEvL4jwbW6rvVkiSBqhsvh6HdMs5MJItjKRkWaHdIi87JxkuWaw== yubikey-25423242"
      # YubiKey 5 NFC (0006:16601241)
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDDkOdQawLu2OHTjsqrrOz+Epax3BzwfXgNBclkL+hQrDdTBLQIn91XVFxljFveROn19BGO4a7fOp8vqhpqW/IY6yq0fi3NjMW3MJSfgT0g7glbdwLAiXaMy9ZyjQD4Pj0oriR9Cb1KFed/4a4DjH9HUgut0G0DXzOai+6lJy+JWqFcCg9UyCldOqoKkh3mv68wRJIti1REM7tDmHta1QEWGKuBOT8W+JdNZU9qgEDuZEd1XHu0PiNxamDpQ1sTSpzWTg177kFalBJLeaCav32K24ea7DVF5zGSCWMdpihf7UtkcnZILvAMFxxEzJoGhYVl0xZlrG+XnH6jpC1Z1v59oG5s2AHuhswXMjFqtNwJtLjAbfEEIScHB3Se1F3DTCdobFVh7kz2WuZso+ncwvGPBrCUsjPKm1cSEFBjOikWRlzW5SjToORkhOfZIs2ll/9FTJfpeAvxFOBuNf4TWIIAP5xfgs7ZkkUzZS8oNIMKwsGShpfnOJv6ksJDVd2M3huksZ4FT7Kf/orzKvRROKDHrFPAEdzmVtxOPrKAoPszq86WOitALgN9zYsUKN2ksyLpfCns4DbNryfp/WaAYMysd6R6VuGJ5DtEuFivDfmTwoTWmZyNObzA0QdNHKFSd+f/lTjkfbEjuYKUOEYkSULNaviQa+67Go1XnFBLMq6K0Q== yubikey-16601241"
      # backup key living in KeePassXC
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVACYpeNMmvxDqp6wkUkz42gRMHn1ZzlgNOu0sru9V8V4V1NRf2Z2wTgmDh3HL5OgpDaXNB/bRu7o/h5b4v09WbKIPgon6LhuLrFcj+op7sfBDlhTq+qnK/4KyJeYd2PmMYr0DneTFEboitrWN/08hB3bscED0K7rqd2REC3wCxquc0u6jwjQyVil7gCXjnXfdQKWWMSGipEvSZNqsuPSfCDnfjWJFSlIlmfqGYOBoPD6F880cVa7aSKl+3k1cY1Hr8cMHJg9LlBRfjhaqumhz3mzK3na2LcFx+RXghQgvixxVP3jrK41cQSLoy66NXcxtD5bsoh/veKBQOo2WVeDO+nLzO59RK9MRIFtNIjsF5J6V7uvHnnco++uaBnvAdLtQTRlxhDm36C3TVfPuRvMW/6qnV5cP2qpjq0wHyTnZQ2mcc/WI5UATtOWiBjE+fycBlhFdDnBRK0TNNQTyHI2iqNlR636KNq/umd9/xhA1uEMTPD3trz2u95Nv+ZmzW4qC5IMG0UU6YN+7NttdbnEovQdCK8xbSQdTQvOdaKBJ0xWs7TBzSyyAogNvwuRQXIlz7VwlXE/5D8Pg6WQIf7/XY1BYMFBOXcvSIaeRTm9nzhsuOM6U4dTPy4PxuE2190Zb2riPk5CITTQjzVv9D2ueLqaeD+TcNOvwjvbZEtx7zuxxEllznVsZmLYQN9kzgLGd/pDu4tu6lyk4tzwKwOK57XqU0VFs1bYFjP0WH94e2GJXF8mXO8u950hrYTbFaU1Wo/kgrnDj2+mldYH+xYsP0XBXpLvorCma0jB+HQ3jJIlIu/KMe9cMZk5VA5qQhTb4h7/jaBvM3vZqkG8L8RI2mBPsb/OKslJCM/oyNSSxZmVdxvuHXte2sKGAFmFH2+lsSbqkSYgA4ZVoLFhT2AWhuKGOn/+pLV7BBACx1w23nvwk8t1/KWG16YGDmS5aFERtUm/fGjsT2Ue0CDBzq6OgZq1jnDD0tsZKb+r1zhbXMYLyZLGbnxmQFN9vt4KczKBEPj5lIhxgJ860a/f+fQTaWqIk3rBdOUIANgsyV3HF48pPeGbSs41//DzSmPoaTWR2R+rQo/9kKMowUY7kvznJ5+jOcY9E0xjHewBHvInAy7Fua44l4Bw/Xx1DGPcaQ3G1CBSB+a2oaqqsqcVam+mXSamiXePGsuHHByjwKgrAML15U+rX3y84pbONMrZcrU4qiXHK9BMJYcRfKCCSFLS2433KZbuD73QYuh0IdGbWitVt6r3zqhcZsYyhyag5btbfIN6XS/n5R7uF63o4HMaET8+9Sy0lMErn8mVfjYPmsS2KB0KrXkS9l6aXlH0CSohxl4G74qfxUMtLpa40kT9g/fXLggu92JVF8vnpSkGIH1z3C5szarbuyxagsEzfnOLdqRZnL8WmdSwsRYYIdpFg9lMkH1c1nFqUl+qPyk6vEneQgR6y5q5OgRJNzhPVzp3qv5ZG4M81630Sp4EKPPm2RKyUc+wpBuaonaEKUM7Ewcu04IO2G9RYlGQLfl/q8p2rRpyDMuDn6/ztMMYpjuUCm/BU0qeZmKk0p6hQW0aMkjl2VPYumhiPelOkqS+YNRUDz1BHAi6OoF3mLaYzTLXFRd23hUxVphg0y8iDVswPWFILHAo/LU73Eo3ZJSi+Duzde5cBh5Nv6tYy6V/OHXyDh+c422jDidfvLCM2fa1lmRCFjUoAzE3TsZxqCq4PXxOwAgIx0GjoR7z8fIXEtgdw2Mrnx/RTIuYBnD7s+qjyCCn3B9i8ldXnvwNUXU89gVBaD michaili-backup-keepassxc"
    ];
    hashedPasswordFile = lib.mkIf (hashedPasswordPath != null) hashedPasswordPath;
    # for systems with OpenSSH PAM disabled, this will let the default user login with
    # only tested with the perl user/group script, might not work with
    # systemd-sysusers or userborn
    hashedPassword = lib.mkIf (hashedPasswordPath == null) "*";
  };

  # non-hive SSH servers I have access to
  mich.ssh.hosts = {
    "nectarine.whatbox.ca" = {
      publicKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN53CQPYz1vCd++lWDxwtrP42pL5nNAragYL2aBqMB2H"
        "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBACBzFwIxrfnYQeCYlgCQpZ9tkKuM9zDMgbHhO6YKuz703xA7oEb2ES5zETGXxULun9mjw8xDk+GW0t81QAeOX7/uQEQ9dQCV9Agk3xVOWRImvNV4GLeDRuTlmbLrlPp4Mz07Q734i3PJs5dPjjeRroVqGTKhDrzask1XrkcodcIuYNkEA=="
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCuRk30XTpE8XSXMO3U9v1ErEftXyePAVIVw2XC4rQK/J5pi/xLpjlQVwpEfI7Nfgtggbu47JGk+oou2WmEZP6b+YqTwWlT65S0BITeeneH8bDsG057RqMLwr98kPnt1R7Jc7urIvBUPy605tvhxc5bVCaiC5ulje9l8+FV0gtUu1EKb5pGufuy6Tn7nKs2sRvpfJjUgrj+nLyFm1OZAvCmTPSXjJJvq7Qqyg4OljPOTBdz6QPAMhFXcgAy8yb8cZ4BqhhZqoDAKCcFFDvWooHTXXlPC+xNN2sLNl1/rizFJ+WInwgwot4VY6wH8jJ1wY2oHO2ddnXt/8rg/pLDoQy5"
      ];
      extraConfig.User = "michailik";
    };
    "eris.whatbox.ca" = {
      publicKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFDj4nzQCi3x06rxe7whNPh5bo5pAhhSJiONIlrNMPF9"
        "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBAAvFV3Oj30P0oExrzB87imf79lu8jUXQunagu/VgeEJ494NXz+eFrM9rV2Dg+jcyYcNoCU0NUlBwQBJxvyxUkn23wB51FatZ1ZvL06bJ7xNJzReWiBwMxv+Vi1SL6vzpJgu4WwAWjGk2mWs4VcWEkYYImzy1BSgNE18qC8zMom8XbTa9Q=="
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDBGBipovBxJb3BmAJJXLquDFyA1mqcXAe5YWl7xt7FgGp2acZnux0qXN81uviSKPec2l1k5J16Okpj/pT6zW5XPyIF1X6/cET8MzBmzbQemcrXbX7e891C+UXJc3WJmC6QlYOo49hgjBCcQPu8IANv2hUhFs5MIRvywMU5ektDMcxP1+NUo8pvQoW1JaSy1gaUufq3ZN+yyzYF3eOWv8SL3gP9DuX1RRe7dsrUGjvR832V+C54trI898KbzVqLm1lQg9QfEyDUE1mIzF7NHCw4hIBGBV84cJQSIQzZ7mKcXY+Db7MDPuidZF7zQS768Shie+865ttCvFve7vQsfXLT"
      ];
      extraConfig.User = "michailik";
    };
  };
}
