using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261230175036_ProfileLinks : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "profile_links",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                from_id = table.Column<Guid>(type: "uuid", nullable: false),
                to_id = table.Column<Guid>(type: "uuid", nullable: false),
                accepted_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_profile_links", x => x.id);
                table.ForeignKey(
                    name: "fk_profile_links_users_from_id",
                    column: x => x.from_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "fk_profile_links_users_to_id",
                    column: x => x.to_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "ix_profile_links_from_id_to_id",
            schema: "palier",
            table: "profile_links",
            columns: new[] { "from_id", "to_id" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_profile_links_to_id",
            schema: "palier",
            table: "profile_links",
            column: "to_id");
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "profile_links",
            schema: "palier");
    }
}
