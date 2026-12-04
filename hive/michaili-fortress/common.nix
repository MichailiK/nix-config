{iliPresets, ...}: {
  mich.hive = {
    ssh = {
      knowNodesPublicKeys = true;
      trustedWithAgentForwarding = true;
      publicKeys = [
        "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAExuq6zxDY+1Pi8MWPn+iTQc1aAhdpZJfqQeGLXLkaFaGORlcXCRW6d0qAA97masAYvJyKSeJwfpgz6a/zZ73+xTOyxbGLjN3if3hKuylPSDuAqrpHEOqndImKTJcMhBUwauuGNpAleKv0Q4H0wrFZ9Pvg7ZvpHcKTdlVkcBSAQ71FFBceDwJrWOd7vzqJs9DSxdM2W5pi+1TvK258fSQh4jvdklfFALP6DN+hvZvGMCYY6nPpkQCficNHBxvcYRNPT7WGB4vrUw8NbGIuQ5JYDga/DC+4iAQQ+LzgiXft5ychRM+lVn/bKMuVQXIWxdDQHjdNeRk9KCJuuSSf8GnayBik6S3Ak171+rmnnWA65OoeATHxBo1xFhnpojSS1qilCW1bJyhp4Q4IjAR/jljwveW4iZt4tzEG9lzwiYHWY1ApM7/GUVDLHQJsWgrYyh4hUlq1y1aGb10hjB2qxFuq4ukA5LwMNqxh9q0tD9PIUFUqTDXjhAoxBtoBzmFRXG4sN0Z7sMnwbPjH5+Fvkr/OLTVaWEuhByTvoRS1FVu7DSmWvBScKwrc57RDY6ou7bdc4H/NKcU6C+wo+xQv2l9Ngv/YRLSizIz2BhFQiKJfjcp8PwAubzDqTwJ1iwx3NLPeLYY1fnZLx6mJaK9uGL3QwGXRP/0r2u41PokGbX/gp4TUn5NFUSIs7tk7x/zYghr1NXr1TiymD8E2yU6fNAX4ndiK8l9PijL5TgIqcDeUSPqyp/hfV9pZVMFZTbV5wnudu8XH/pgy87cSUncoB7eJoyPIP7Q6xg2ZXghxSyNYQ1aeob20f3SLlyJtwqO60vvZygr+VVDxnX50OYDibVioN9oLRSS5AQuw6xki+zxdDZxWmNBqCyTIVS4c+2eKM7xNT25nBDAJmOl4LsRCIlSPLDSrTVLkwZ5hY+3/+PikBDUWBD2tjUYf3GOIMJiMKvuPuJBtbN5pAOGfy4fTkr/fL5JX4lXJ/xB1fdevP9UiZnt2607h99HEe9z0DRf15oIEGzFiy2LqoUzWVQ1meZLwKpFpJ1rnmBOVFzpLVJgtG8OC05Bi/2Ybqjwwzzjiilz2yGgIEVuK2iRiSEuA6CJXB3oGaeC9qUPE0L9PAtbPRboV7iUyuwsuUfrcWjc4YHW6saAvwdc5qsRsmXExHbkSPCvhKJkHwFGJZfFsbSnC2mh59Dc0/mhnt1ItokOw09D5ezMYZa+kPtZCjZq0KPnm0+j9lLlv0oTOmgBeVYmzj4iaFq5YFjkkh3EVHfu3DXziud+d+4KiebNJeNbYohHheYZMgXaT/U9+74WWiJjByX8lWs/uEK7WcEubJcVLXEukTZBSVRjovCRw4GNsYH+sDnMUACL+3+8X0TkpVq/BnZTUVLzWzcVccq5oTKAVnnH+pHq8/dfEuZEK23XTXP8eDGsL+hgVwas3mAbjpzLNRi1CYfca7KntsyT63mdo+m1WeizwOLLaqD1o2TfU9fwMDlaf0eJ1SXY2lhhcypQ6r5FMwHqF7e5tOqluyKUC6dpSjgN0mf0QfWBC7jZGE2cWp3GCleZp6qMSUy/5O9m57m8ab8s5uH5KKB4MMa0YNHZqkVnTV0kCH/eTZgeZRmzJxlOy0qt/mdpaVXxto4D1VS6oHzQiu9uD8vW9APn2mZqPkc9pwm/RfB2b21c8qrDOpoOhKMvH3V7YgSW59l0iNPrPXFfXnBP51Mf+Rvhk4XkBPXhC2/vUej/NYqxDw67+FeTAyDX9lfgN3S0bDsDYloy19uDsUmmRHdWpQn5N4DV"
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMG2QkFvXuCT1WH17D3lTAEf5w0EGb3W9JKbA122Ir8R"
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCimyHRgPmQGjw3m1kzsYJXg6w7eF2SLeaL5G2GBhAZoou4AVJAy/yXLpo4Jgd51cnMqSHsUMeKgM+cDfh3ytIQ8ogsiVDeHzBDt3fJ6Vftv58G8PFrhFaakOzkCfHl1bVfQE3PRZsRt1zNI9PJu5lZtnpnbo2rf5K0JR3LvKp1PmBUc6ttQ4Mvda55km3g3ZqWhyASbm2xg9zQC3xzr1QJ5Qulxmhk6VzYbT971OvdFG/pRU6pvY8P8auRdjr8lzzwFylv6Xs3H0OaszK3syEKeidFqeQRspuXipUdBjdx8EWJLskiexiutXBCGZ66+A6S56k1BGkvTFkMY6rAK/ra+9FvOGiLkB+GBDIjSJJzwmYm6YBkG1GBC3D0pTheLIGVngsjRcElcJis93XIjpS8plohdNv+AzTCleohPV1rGLppBemjWuwcbv8LM6gMAVucXluVSOZxNYnBwRxpep4uqR8qwwnbR+ktroSdPxMfQHoDQbq0ouAJBlm0a9YhdRjqLxt8m9x5O5Z+sLWVX90wV0XO/igDAg5owtXzS6YeLXaCKAqN3ROHOg6KKM94HlFqv1nt5746y5IdD64/A8JvjvL/nfXpf+EUtmixWuesa1lxK51rY3084re8Sx6KcpoBDRNlqkxMSDTQzeenhHrHx9Fv7vq972pexSClZfzeRw=="
      ];
    };
  };

  networking.hostName = "michaili-fortress";

  imports = builtins.attrValues {
    inherit
      (iliPresets.desktop)
      kde
      ;
    inherit
      (iliPresets.hive)
      base
      keepassxc
      printing
      restic
      yubikey
      ;
    inherit
      (iliPresets)
      audio-vst
      comma
      nix
      short-wireless
      openssh
      ;
  };

  system.stateVersion = "23.11";
}
