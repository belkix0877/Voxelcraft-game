// Voxelcraft data: graphics presets. Plain data only (JSON-shaped) — no code.
// rd: view distance in chunks · simDist: chunks around you where mobs, crops and liquids keep updating
// entityDist: blocks within which creatures are drawn and animated · resScale: render scale · hidpi: full | balanced | fast
VC.data('presets', {
  "low":    { "rd": 4,  "resScale": 0.8, "dynRes": true,  "hidpi": "fast",     "smooth": false, "ao": false, "leaves": "fast",  "clouds": "off",   "particles": "reduced", "mipmaps": false, "msaa": false, "wave": false, "water": false, "weather": true, "shadows": "off",   "post": false, "shading": "fast",  "tufts": false, "simDist": 3, "entityDist": 32 },
  "medium": { "rd": 6,  "resScale": 0.9, "dynRes": true,  "hidpi": "balanced", "smooth": true,  "ao": true,  "leaves": "fancy", "clouds": "fast",  "particles": "all",     "mipmaps": true,  "msaa": false, "wave": false, "water": true,  "weather": true, "shadows": "low",   "post": false, "shading": "fancy", "tufts": false, "simDist": 4, "entityDist": 48 },
  "high":   { "rd": 9,  "resScale": 1,   "dynRes": false, "hidpi": "balanced", "smooth": true,  "ao": true,  "leaves": "fancy", "clouds": "fancy", "particles": "all",     "mipmaps": true,  "msaa": false, "wave": true,  "water": true,  "weather": true, "shadows": "high",  "post": true,  "shading": "fancy", "tufts": true, "simDist": 5, "entityDist": 64 },
  "ultra":  { "rd": 12, "resScale": 1,   "dynRes": false, "hidpi": "full",     "smooth": true,  "ao": true,  "leaves": "fancy", "clouds": "fancy", "particles": "all",     "mipmaps": true,  "msaa": true,  "wave": true,  "water": true,  "weather": true, "shadows": "ultra", "post": true,  "shading": "fancy", "tufts": true, "simDist": 6, "entityDist": 96 }
});
