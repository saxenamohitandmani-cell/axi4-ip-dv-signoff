"""Run each selected scenario twice. Requires Python 3.9+ and the compiled Vtb."""
from pathlib import Path
from collections import Counter
import argparse, csv, re, subprocess, tempfile, os
HERE=Path(__file__).resolve().parent
FIELDS="ns rst_n sel enable write address_hex wdata_hex rdata_hex ready err".split()
WIDTHS=[1,1,1,1,8,32,32,1,1]
# Expected directed failures. Compare report IDs as well as overall counts.
CASES={1:('factory',2,['FACTORY']),2:('wait',2,['APB_HOLD']),
       3:('handles',3,['ALIAS']),4:('fifo',8,['READBACK']),
       5:('ral',2,['READBACK','RAL_DATA']),6:('w1c',3,['READBACK']),
       7:('closure',5,['BUS_ERR'])}

def waveform(path, rows):
    """Re-encode sampled pins as a VCD. No unsampled activity is inferred."""
    with path.open('w') as f:
        print('$timescale 1ns $end\n$scope module samples $end',file=f)
        for idx,width in enumerate(WIDTHS):
            print(f'$var wire {width} v{idx} {FIELDS[idx+1].removesuffix("_hex")} $end',file=f)
        print('$upscope $end\n$enddefinitions $end',file=f)
        for row in rows:
            print('#'+row[0],file=f)
            for idx,(value,width) in enumerate(zip(row[1:],WIDTHS)):
                val=int(value,16)
                print(f'b{val:0{width}b} v{idx}' if width>1 else f'{val}v{idx}',file=f)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--lab',choices=CASES,type=int)
    p.add_argument('--binary',type=Path,default=HERE/'obj_dir'/'Vtb')
    args=p.parse_args()
    if not args.binary.exists():raise SystemExit('Build first with bash build.sh')
    out=Path(tempfile.mkdtemp(prefix="run-",dir=HERE))
    print("Output",out)
    all_ok=True
    with (out/'results.csv').open('w',newline='') as table:
        writer=csv.writer(table)
        writer.writerow(['lab','case','variant','accepted','warning_count','error_count','error_ids','matches_expectation'])
        for lab,(name,count,expected) in CASES.items():
            if args.lab and lab!=args.lab:continue
            for variant in ['normal','fault']:
                fault=variant=='fault'
                base=out/f'{lab:02}_{name}_{variant}'
                r=subprocess.run([str(args.binary.resolve()),f'+LAB={lab}']+(['+FAULT'] if fault else []),
                                 cwd=out,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=20)
                log=r.stdout.replace(str(HERE)+'/', '')
                if os.environ.get('UVM_HOME'):log=log.replace(os.environ['UVM_HOME'],'<UVM_HOME>')
                base.with_suffix('.log').write_text(log)
                rows=[x.split(',')[1:] for x in log.splitlines() if x.startswith('PIN,')]
                with base.with_suffix('.csv').open('w',newline='') as f:
                    wr=csv.writer(f); wr.writerow(FIELDS);wr.writerows(rows)
                if rows:waveform(base.with_suffix('.vcd'),rows)
                completed=sum(row[1:4]==['1','1','1'] and row[8]=='1' for row in rows)
                ids=re.findall(r'^UVM_ERROR .+? \[([^]]+)\]',log,re.M)
                def total(level):
                    m=re.search(r'^UVM_'+level+r'\s*:\s*(\d+)',log,re.M)
                    return int(m[1]) if m else -1
                wanted=expected if fault else []
                ok=(r.returncode==0 and total('FATAL')==0 and total('ERROR')==len(wanted)
                    and Counter(ids)==Counter(wanted) and completed==count and log.count(' [OBS] ')==count)
                all_ok &= ok
                print(base.name,completed,ids,'OK' if ok else 'CHECK LOG')
                writer.writerow([lab,name,variant,completed,total('WARNING'),total('ERROR'),','.join(ids),ok])
    return 0 if all_ok else 1
if __name__=='__main__':raise SystemExit(main())
