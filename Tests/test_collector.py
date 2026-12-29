from unittest import TestCase, main, mock
from pathlib import Path
import hashlib, json, shlex, tempfile
import sys
import subprocess
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Resources"))
import collect as c

class Checks(TestCase):
    h = "BEGIN\nS NodeName=cybersecurity State=MIXED Gres=gpu:l40:2 CfgTRES=cpu=48,gres/gpu=2 AllocTRES=cpu=20,gres/gpu=2\n"
    b = "BEGIN\nQ yes yes 5 3\n"+''.join("N cyber%02d\nP state free\nP resources_available.Qlist cyber\nP resources_available.ngpus 2\nP resources_assigned.ngpus %s\n"%(i,j) for i,j in enumerate([2,0,1,1],1))
    def setUp(self):
        self.profile = {"hpc_user":"test-hpc", "cetus_user":"test-cetus"}
        self.path = Path("/example group/probe.conf")
        patch = mock.patch.object(c, "managed_profile", return_value=(self.path,self.profile))
        patch.start()
        self.addCleanup(patch.stop)

    def test_shared(self):
        r = c.slurm(self.h+'J|1|RUNNING|gres/gpu:l40:1\nJ|0|RUNNING|gres/gpu:l40:1\nJ|1|PENDING|gres/gpu:2\nJ|0|PENDING|N/A\nEND')
        self.assertEqual(r,dict(mine=[1],free=[0],running=1,queued=1,pending=2))
    def test_explicit_index_only_for_one_gpu(self):
        single = self.h.replace("cpu=20,gres/gpu=2", "cpu=20,gres/gpu=1")
        for ix in [0,1]:
            raw = single.rstrip()+f" GresUsed=gpu:l40:1(IDX:{ix})\nEND"
            self.assertEqual(c.slurm(raw)["singleGPUIndices"],[ix])
        for sample in ["", "gpu:l40:1", "gpu:l40:1(IDX:2)", "gpu:l40:2(IDX:0-1)"]:
            self.assertNotIn("singleGPUIndices", c.slurm(single.rstrip()+f" GresUsed={sample}\nEND"))
        self.assertNotIn("singleGPUIndices",c.slurm(self.h.rstrip()+" GresUsed=gpu:l40:1(IDX:1)\nEND"))

    def test_idle(self):
        s=self.h.replace('MIXED','IDLE').replace('cpu=20,gres/gpu=2','')
        self.assertEqual(c.slurm(s+'END')['free'],[2])
        with self.assertRaises(c.Issue): c.slurm(s.replace('IDLE','IDLE+DRAIN')+'END')
    def test_doubled(self):
        for spec in ['gres/gpu:2','gres/gpu:l40:2','gpu:l40:2']:
            self.assertEqual(c.slurm(self.h+'J|1|RUNNING|'+spec+'\nEND')['mine'],[2])
    def test_nodes(self):
        r=c.pbs(self.b+'M|Q||1\nM|R|(cyber01:ncpus=10:ngpus=2:mem=4gb)|2\nM|R|(cyber03:ngpus=1)+(cyber04:ncpus=4:ngpus=1)|2\nEND')
        self.assertEqual(r,dict(mine=[2,0,1,1],free=[0,2,1,1],running=2,queued=1,pending=5))
    def test_offline(self):
        self.assertEqual(c.pbs(self.b.replace('N cyber02\nP state free','N cyber02\nP state down,offline')+'END')['free'],[0,-1,1,1])
    def test_incomplete(self):
        for raw in [self.b,self.b.replace('yes yes','yes no')+'END',self.b+'M|R||2\nEND',self.b+'M|R|(cyber02:ngpus=1)|1\nEND', self.b.replace('N cyber04','N cyber05')+'END']:
            with self.assertRaises(c.Issue): c.pbs(raw)
    def test_transport(self):
        with mock.patch.object(c,'run',side_effect=[c.Issue('network'),self.b+'END']) as run:
            self.assertEqual(c.poll('cetus','')['route'],'cetus-backup-direct')
            self.assertEqual(run.call_count,2)
        for err in ['config','access','ssh','timeout','scheduler']:
            with mock.patch.object(c,'run',side_effect=c.Issue(err)) as run:
                with self.assertRaises(c.Issue): c.poll('cetus','cetus')
                self.assertEqual(run.call_count,1)
    def test_group_order(self):
        self.assertEqual(c.AUTO, ("cetus-direct","cetus-backup-direct","cetus","cetus-backup",
                                  "cetus-pi3","cetus-pi3-backup","cetus-tcp","cetus-tcp-backup"))
        self.assertNotIn("cetus-win",c.AUTO)

    def test_node_restriction(self):
        for node in (1,2):
            with mock.patch.object(c, "run", side_effect=c.Issue("network")) as run:
                with self.assertRaisesRegex(c.Issue,"network"):
                    c.poll("cetus","cetus" if node==2 else "cetus-backup",node)
                self.assertEqual([call.args[0] for call in run.call_args_list],list(c.AUTO[node-1::2]))

    def test_successful_alias_is_reused(self):
        with mock.patch.object(c, "run",return_value=self.b+"END") as run:
            c.poll("cetus","cetus-pi3")
            run.assert_called_once_with("cetus-pi3",True,self.path,self.profile)

    def test_cetus_only_skips_linux(self):
        del self.profile["hpc_user"]
        with mock.patch.object(c, "run",side_effect=c.Issue("network")) as run:
            with self.assertRaisesRegex(c.Issue, "account"):
                c.poll("hpc","")
            with self.assertRaisesRegex(c.Issue, "network"):
                c.poll("cetus","cetus")
            self.assertEqual([x.args[0] for x in run.call_args_list],
                             [a for a in c.AUTO if c.ROUTES[a][1] is None])


class IsolatedProfile(TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="monitor test ")
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        self.root = home / ".ssh" / "hpc-access"
        self.root.mkdir(parents=True)
        self.pins = self.root / "known_hosts"
        self.pins.write_bytes(b"mock pins, offline only")
        self.profile = {"hpc_user":"test-hpc", "cetus_user":"test-cetus",
                        "pi3_ip":"100.64.12.13", "hpc_ip":"100.64.12.14"}
        (self.root / "profile.json").write_text(json.dumps(self.profile))
        self.path = self.root / "probe.conf"
        self.config = self.root / "ssh.conf"
        # Synthetic HPC Access aliases. Only ssh -G may run. No remote connections.
        text = "# Generated by HPC Access. Test only.\n"
        for alias in ("hpc", *c.AUTO):
            target, original, port, jump, user = self.profile["hpc_ip"],c.HPC_HOST,22,None,"test-hpc"
            if alias != "hpc":
                node, jump, port = c.ROUTES[alias]
                original = target = c.HOSTS[node-1]
                user = "test-cetus"
                if port != 22:
                    target = self.profile["pi3_ip"] if "pi3" in alias else c.RELAYS["cetus-tcp"]
            text += (f"Host {alias}\n    HostName {target}\n    Port {port}\n"
                     f"    HostKeyAlias {original}\n    User {user}\n    ProxyJump {jump or 'none'}\n")
        text += (f'Host *\n    UserKnownHostsFile "{self.pins}"\n    GlobalKnownHostsFile none\n'
                 '    StrictHostKeyChecking yes\n    ForwardAgent no\n')
        self.config.write_text(text)
        self.path.write_text(text+"    BatchMode yes\n")
        for patch in (mock.patch.object(Path, "home", return_value=home),
                      mock.patch.object(c, "PINS_HASH", hashlib.sha256(self.pins.read_bytes()).hexdigest())):
            patch.start()
            self.addCleanup(patch.stop)

    def test_every_hop_uses_managed_configuration(self):
        path, profile = c.managed_profile()
        self.assertEqual(path, self.path)
        real_run = subprocess.run
        def local_only(args, **kwargs):
            self.assertEqual(args[args.index("-F")+1],str(path))
            if "-G" in args:
                return real_run(args, **kwargs)
            for flag in ["-oBatchMode=yes","-oStrictHostKeyChecking=yes","-oForwardAgent=no"]:
                self.assertIn(flag,args)
            if args[-2] in ("cetus","cetus-backup"):
                proxy = next(x.split("=",1)[1] for x in args if x.startswith("ProxyCommand="))
                jump = shlex.split(proxy)
                self.assertEqual(jump[jump.index("-F")+1],str(path))
                self.assertIn("-oBatchMode=yes",jump)
                self.assertEqual(jump[-1],"hpc")
            return subprocess.CompletedProcess(args, 0, stdout="mock data", stderr="")
        with mock.patch.object(c.subprocess,"run",side_effect=local_only):
            for alias in ("hpc",*c.AUTO):
                self.assertEqual(c.run(alias,True,path,profile),"mock data")

    def test_relay_target_mismatch(self):
        with self.assertRaisesRegex(c.Issue,"config"):
            c.validate_alias(self.path, dict(self.profile,pi3_ip="100.64.3.4"), "cetus-pi3")

    def test_wrong_account(self):
        with self.assertRaisesRegex(c.Issue,"config"):
            c.validate_alias(self.path,dict(self.profile,hpc_user="other"),"hpc")

    def test_no_unmanaged_fallback(self):
        with mock.patch.object(Path,"home",return_value=self.root/"empty"), mock.patch.object(c.subprocess,"run") as run:
            with self.assertRaisesRegex(c.Issue,"setup"):
                c.poll("hpc","")
            run.assert_not_called()

    def test_changed_pins(self):
        self.pins.write_text("modified")
        with mock.patch.object(c.subprocess,"run") as run:
            with self.assertRaisesRegex(c.Issue,"trust"):
                c.poll("cetus","cetus")
            run.assert_not_called()

    def test_changed_profile(self):
        self.path.write_text(self.path.read_text()+"    ForwardAgent yes\n")
        with self.assertRaisesRegex(c.Issue,"config"):
            c.managed_profile()

    def test_reject_unknown_directives(self):
        for path in [self.config, self.path]:
            path.write_text(path.read_text().replace("Host *","Include other.conf\nHost *"))
        with self.assertRaisesRegex(c.Issue,"config"):
            c.managed_profile()


if __name__ == "__main__":
    main()
