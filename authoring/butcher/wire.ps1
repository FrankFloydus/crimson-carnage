Add-Type -AssemblyName System.Drawing
$palette=@{apron='37312C';apron_seam='504035';clot='67271D';hide='914035';crease='632B22';hood='2B2420';strap='48392C';pants='45352A';glove='CC8B2D';cuff='DEA139';amber='AB6B15';boot='514E30';sole='1E1918';gauntlet='66342B'}
foreach ($name in 'Smock','Limbs'){
  $data=Get-Content "$PSScriptRoot/$name.json" -Raw|ConvertFrom-Json
  foreach($layer in 'Wire','Material'){
    $bmp=[System.Drawing.Bitmap]::new(768,768)
    $ctx=[System.Drawing.Graphics]::FromImage($bmp)
    $ctx.Clear([System.Drawing.Color]::FromArgb(26,24,24))
    foreach($face in $data){
      $pts=[System.Drawing.PointF[]]@($face[1]|ForEach-Object {[System.Drawing.PointF]::new(($_[0]*768),((1-$_[1])*768))})
      $color=[System.Drawing.ColorTranslator]::FromHtml('#'+$palette[$face[0]])
      $fill=[System.Drawing.SolidBrush]::new($color)
      $ctx.FillPolygon($fill,$pts)
      $fill.Dispose()
      $edge=if($layer -eq 'Wire'){[System.Drawing.Color]::FromArgb(90,248,228,198)}else{$color}
      $line=[System.Drawing.Pen]::new($edge,1)
      $ctx.DrawPolygon($line,$pts)
      $line.Dispose()
    }
    $bmp.Save("$PSScriptRoot/$name$layer.png")
    $ctx.Dispose();$bmp.Dispose()
  }
}
