#!/usr/bin/env python3
"""Top-1 accuracy of VGG-16 on the ImageNette validation set before and after the
global 50% L1 magnitude pruning used in array_avg.py.
A prediction counts as correct only if the 1000-way argmax equals the true ImageNet class.
Writes results/prune_accuracy.csv.

    python prune_accuracy.py <vgg16 weights> <imagenette val dir>
"""
import os, sys, torch
from torchvision import transforms
from PIL import Image
from array_avg import load_model
WNID = {"n01440764": 0, "n02102040": 217, "n02979186": 482, "n03000684": 491, "n03028079": 497,
        "n03394916": 566, "n03417042": 569, "n03425413": 571, "n03445777": 574, "n03888257": 701}
weights, val = sys.argv[1], sys.argv[2]
torch.set_num_threads(min(32, os.cpu_count()))
tf = transforms.Compose([transforms.Resize(256), transforms.CenterCrop(224), transforms.ToTensor(),
                         transforms.Normalize([0.485, 0.456, 0.406], [0.229, 0.224, 0.225])])
items = [(os.path.join(val, c, f), WNID[c]) for c in sorted(os.listdir(val)) for f in sorted(os.listdir(os.path.join(val, c)))]
subset = {p for c in sorted(os.listdir(val)) for p in [os.path.join(val, c, f) for f in sorted(os.listdir(os.path.join(val, c)))[:10]]}
models = {"unpruned": load_model(weights, 0.0)[0], "pruned_50": load_model(weights, 0.5)[0]}
hit = {k: 0 for k in models}; hit_sub = {k: 0 for k in models}
with torch.no_grad():
    for i in range(0, len(items), 64):
        chunk = items[i:i + 64]
        x = torch.stack([tf(Image.open(p).convert("RGB")) for p, _ in chunk]); y = torch.tensor([l for _, l in chunk])
        for k, m in models.items():
            ok = (m(x).argmax(1) == y)
            hit[k] += int(ok.sum()); hit_sub[k] += sum(int(o) for o, (p, _) in zip(ok, chunk) if p in subset)
        if (i // 64) % 10 == 0: print(i, len(items), flush=True)
with open("results/prune_accuracy.csv", "w") as f:
    f.write("model,images,top1_%,top1_on_100_image_subset_%\n")
    for k in models:
        f.write(f"{k},{len(items)},{100*hit[k]/len(items):.2f},{100*hit_sub[k]/len(subset):.1f}\n")
print(open("results/prune_accuracy.csv").read())
